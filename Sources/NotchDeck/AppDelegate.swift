import AppKit
import NotchDeckCore
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotchPanelController?
    private var metrics: MetricsService?
    private var media: MediaService?
    private var statusItem: NSStatusItem?
    private var loginItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = StateStore(url: StateStore.defaultURL())
        let model = AppModel(store: store)
        let controller = NotchPanelController(model: model)
        self.controller = controller
        let environment = ProcessInfo.processInfo.environment
        if environment["NOTCHDECK_START_EXPANDED"] == "1" {
            model.setExpanded(true)
        }
        controller.show()
        if environment["NOTCHDECK_REGULAR"] == "1" {
            // Test mode only: the UI driver reads the frontmost app's accessibility tree,
            // and the non-activating panel never makes the app frontmost on its own.
            NSApp.activate(ignoringOtherApps: true)
        }
        if let readyFile = environment["NOTCHDECK_READY_FILE"], !readyFile.isEmpty {
            FileManager.default.createFile(atPath: readyFile, contents: Data())
        }

        let metrics = MetricsService()
        self.metrics = metrics
        let debug = environment["NOTCHDECK_DEBUG"] == "1"
        var delivered = 0
        metrics.start(interval: model.state.sampleInterval) { snapshot in
            DispatchQueue.main.async {
                model.apply(snapshot: snapshot)
                delivered += 1
                if debug {
                    FileHandle.standardError.write(Data("sample \(delivered) cpu=\(snapshot.cpu.busy) activation=\(NSApp.activationPolicy().rawValue)\n".utf8))
                }
            }
        }

        let media = MediaService()
        self.media = media
        controller.mediaService = media
        var mediaUpdates = 0
        var emptyUpdates = 0
        media.start { playing in
            DispatchQueue.main.async {
                model.apply(nowPlaying: playing)
                if debug {
                    // Counts and state only. Never logs the track, artist or artwork.
                    mediaUpdates += 1
                    if playing.isEmpty { emptyUpdates += 1 }
                    if mediaUpdates <= 3 || mediaUpdates % 20 == 0 {
                        FileHandle.standardError.write(Data("media updates=\(mediaUpdates) empty=\(emptyUpdates) latestEmpty=\(playing.isEmpty) playing=\(playing.isPlaying) appleScriptOptIn=\(MediaService.appleScriptOptIn)\n".utf8))
                    }
                }
            }
        }
        if model.state.showMenuBarFallback { installStatusItem() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        metrics?.stop()
        media?.stop()
        controller?.model.flush()
    }

    // MARK: - Settings menu (opt-in launch at login, nothing enabled automatically)

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "NotchDeck")
        let menu = NSMenu()
        let login = NSMenuItem(title: "Launch at login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        if #available(macOS 13.0, *) {
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        } else {
            login.isEnabled = false
            login.title = "Launch at login (needs macOS 13)"
        }
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit NotchDeck", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
        loginItem = login
    }

    @objc private func toggleLaunchAtLogin() {
        guard #available(macOS 13.0, *) else { return }
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSSound.beep()
        }
        loginItem?.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}
