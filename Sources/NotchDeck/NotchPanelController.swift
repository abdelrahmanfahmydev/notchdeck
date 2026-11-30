import AppKit
import QuartzCore
import NotchDeckCore
import SwiftUI

final class DeckPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Owns the borderless panel that lives at the notch and the expand/collapse
/// animation. Everything user-visible hangs off this object.
final class NotchPanelController {
    let model: AppModel
    var mediaService: MediaService?

    private let panel: DeckPanel
    private let viewModel: DeckViewModel
    private var hosting: NSHostingView<DeckRootView>?
    private var hoverView: HoverView?
    private var collapseWork: DispatchWorkItem?
    private var expandWork: DispatchWorkItem?
    private var monitors: [Any] = []

    private let collapsedHeight: CGFloat = 30
    private let expandedSize = CGSize(width: 560, height: 216)

    init(model: AppModel) {
        self.model = model
        self.viewModel = DeckViewModel(model: model)
        self.panel = DeckPanel(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 30),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .utilityWindow
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    deinit {
        for monitor in monitors {
            NSEvent.removeMonitor(monitor)
        }
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Lifecycle

    func show() {
        installContentIfNeeded()
        apply(expanded: model.state.isExpanded, animated: false)
        panel.orderFrontRegardless()
    }

    private func installContentIfNeeded() {
        guard hosting == nil else { return }
        let hover = HoverView(frame: panel.contentRect(forFrameRect: panel.frame))
        hover.autoresizingMask = [.width, .height]
        hover.onEnter = { [weak self] in self?.scheduleExpand() }
        hover.onExit = { [weak self] in self?.scheduleCollapse() }

        let actions = DeckActions(
            open: { [weak self] in self?.open() },
            close: { [weak self] in self?.close() },
            select: { [weak self] tab in self?.select(tab: tab) },
            media: { [weak self] command in self?.media(command) },
            refreshMedia: { [weak self] in self?.refreshMedia() },
            allowPlayers: { [weak self] in self?.mediaService?.allowPlayerControl() },
            seek: { [weak self] seconds in self?.mediaService?.seek(to: seconds) }
        )
        let root = DeckRootView(viewModel: viewModel, actions: actions)
        let hosting = NSHostingView(rootView: root)
        hosting.frame = hover.bounds
        hosting.autoresizingMask = [.width, .height]
        hover.addSubview(hosting)
        panel.contentView = hover
        self.hoverView = hover
        self.hosting = hosting

        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown], handler: { [weak self] _ in
            self?.scheduleCollapse()
        }) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown], handler: { [weak self] event in
            if event.keyCode == 53 {
                self?.close()
                return nil
            }
            return event
        }) {
            monitors.append(monitor)
        }
    }

    // MARK: - Actions used by the views

    func open() {
        cancelPending()
        apply(expanded: true, animated: true)
        model.setExpanded(true)
    }

    func close() {
        cancelPending()
        apply(expanded: false, animated: true)
        model.setExpanded(false)
    }

    func toggle() {
        if model.state.isExpanded { close() } else { open() }
    }

    func select(tab: DeckState.Tab) {
        model.select(tab: tab)
    }

    func media(_ command: MediaCommand) {
        mediaService?.send(command)
    }

    func refreshMedia() {
        mediaService?.refreshViaAppleScript()
    }

    // MARK: - Hover

    private func scheduleExpand() {
        collapseWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.model.state.isExpanded else { return }
            self.open()
        }
        expandWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    /// Test mode only (NOTCHDECK_PIN=1): hover and outside clicks do not auto-collapse, so a
    /// driver without a real pointer sees a stable expanded panel. The close button still works.
    private let pinned = ProcessInfo.processInfo.environment["NOTCHDECK_PIN"] == "1"

    private func scheduleCollapse() {
        if pinned { return }
        expandWork?.cancel()
        guard model.state.isExpanded else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.hoverView?.isMouseInside == true { return }
            self.close()
        }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + model.state.collapseDelay, execute: work)
    }

    private func cancelPending() {
        expandWork?.cancel()
        collapseWork?.cancel()
    }

    // MARK: - Geometry

    private var currentScreen: NSScreen {
        panel.screen ?? NSScreen.main ?? NSScreen.screens[0]
    }

    private func targetFrame(expanded: Bool) -> NSRect {
        let screen = currentScreen
        let layout = NotchGeometry.layout(for: screen)
        let top = screen.frame.maxY
        if expanded {
            return NSRect(
                x: screen.frame.midX - expandedSize.width / 2,
                y: top - expandedSize.height,
                width: expandedSize.width,
                height: expandedSize.height
            )
        }
        let width = max(200, layout.notchWidth + 44)
        let y = top - max(layout.notchHeight, 24) - collapsedHeight + 6
        return NSRect(x: screen.frame.midX - width / 2, y: y, width: width, height: collapsedHeight)
    }

    private func apply(expanded: Bool, animated: Bool) {
        let frame = targetFrame(expanded: expanded)
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    @objc private func screenParametersChanged() {
        apply(expanded: model.state.isExpanded, animated: false)
    }
}

/// Reports hover so the deck can expand on the way in and collapse on the way out.
final class HoverView: NSView {
    var onEnter: (() -> Void)?
    var onExit: (() -> Void)?
    private var tracking: NSTrackingArea?

    var isMouseInside: Bool {
        guard let window else { return false }
        let location = window.mouseLocationOutsideOfEventStream
        return bounds.contains(convert(location, from: nil))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking {
            removeTrackingArea(tracking)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        onEnter?()
    }

    override func mouseExited(with event: NSEvent) {
        onExit?()
    }
}
