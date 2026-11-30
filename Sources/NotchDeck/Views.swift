import AppKit
import NotchDeckCore
import SwiftUI

/// Callbacks the views use, so no view has to hold the panel controller.
struct DeckActions {
    var open: () -> Void
    var close: () -> Void
    var select: (DeckState.Tab) -> Void
    var media: (MediaCommand) -> Void
    var refreshMedia: () -> Void
}

struct DeckRootView: View {
    @ObservedObject var viewModel: DeckViewModel
    let actions: DeckActions

    var body: some View {
        let _ = viewModel.tick
        let model = viewModel.model
        return Group {
            if model.state.isExpanded {
                ExpandedDeck(model: model, revision: viewModel.tick, actions: actions)
            } else {
                CollapsedDeck(model: model, revision: viewModel.tick, actions: actions)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Collapsed

struct CollapsedDeck: View {
    let model: AppModel
    /// Bumped on every model change. AppModel is a class, so without a changing value
    /// SwiftUI sees identical inputs and skips re-evaluating this view.
    let revision: UInt64
    let actions: DeckActions

    private var cpu: String {
        guard let snapshot = model.snapshot else { return "--" }
        return Format.percent(snapshot.cpu.busy)
    }

    private var glyph: String {
        model.nowPlaying.isPlaying ? "play.fill" : "music.note"
    }

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color.green.opacity(0.85))
                .frame(width: 6, height: 6)
            Text(cpu)
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundColor(.white.opacity(0.92))
                .accessibilityIdentifier("CollapsedCPU")
            Rectangle()
                .fill(Color.white.opacity(0.18))
                .frame(width: 1, height: 12)
            Image(systemName: glyph)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.white.opacity(0.75))
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.82))
                .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.5))
        )
        .contentShape(Capsule())
        .onTapGesture { actions.open() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("DeckOpen")
        .accessibilityLabel("Open NotchDeck")
        .accessibilityValue(cpu)
    }
}

// MARK: - Expanded

struct ExpandedDeck: View {
    let model: AppModel
    /// Bumped on every model change. AppModel is a class, so without a changing value
    /// SwiftUI sees identical inputs and skips re-evaluating this view.
    let revision: UInt64
    let actions: DeckActions

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().background(Color.white.opacity(0.08))
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(0.86))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 0.5)
                )
        )
        .accessibilityIdentifier("DeckPanel")
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("NotchDeck")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white.opacity(0.85))
                .accessibilityIdentifier("DeckTitle")

            Spacer(minLength: 8)

            ForEach(DeckState.Tab.allCases, id: \.rawValue) { tab in
                TabButton(
                    title: tab.title,
                    identifier: tab == .system ? "TabSystem" : "TabNowPlaying",
                    isSelected: model.state.selectedTab == tab
                ) {
                    actions.select(tab)
                }
            }

            Button(action: actions.close) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.6))
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("DeckClose")
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var content: some View {
        switch model.state.selectedTab {
        case .system:
            SystemTab(model: model, revision: revision)
        case .nowPlaying:
            NowPlayingTab(model: model, revision: revision, actions: actions)
        }
    }
}

struct TabButton: View {
    let title: String
    let identifier: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(isSelected ? .white : .white.opacity(0.5))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isSelected ? Color.white.opacity(0.14) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(title)
        .accessibilityValue(isSelected ? "selected" : "idle")
    }
}

// MARK: - System tab

struct SystemTab: View {
    let model: AppModel
    /// Bumped on every model change. AppModel is a class, so without a changing value
    /// SwiftUI sees identical inputs and skips re-evaluating this view.
    let revision: UInt64

    /// Host name without the domain, capped so a long machine name cannot crowd the footer.
    static func shortHost(_ host: String) -> String {
        let first = host.split(separator: ".").first.map(String.init) ?? host
        if first.isEmpty { return "mac" }
        return first.count > 18 ? String(first.prefix(17)) + "…" : first
    }

    var body: some View {
        let snapshot = model.snapshot
        return HStack(spacing: 10) {
            MetricCard(
                title: "CPU",
                identifier: "CPU",
                value: snapshot.map { Format.percent($0.cpu.busy) } ?? "--",
                detail: snapshot.map { "user \(Format.percent($0.cpu.user)) · sys \(Format.percent($0.cpu.system))" } ?? "waiting for a sample",
                history: model.cpuHistory,
                ceiling: 100
            )
            MetricCard(
                title: "Memory",
                identifier: "Memory",
                value: snapshot.map { Format.percentFraction($0.memory.usedFraction) } ?? "--",
                detail: snapshot.map { "\(Format.bytes($0.memory.used)) of \(Format.bytes($0.memory.total))" } ?? "",
                history: model.memoryHistory,
                ceiling: 100
            )
            MetricCard(
                title: "Disk",
                identifier: "Disk",
                value: snapshot.map { Format.percentFraction($0.disk.usedFraction) } ?? "--",
                detail: snapshot.map { "\(Format.bytes($0.disk.free)) free of \(Format.bytes($0.disk.total))" } ?? "",
                history: model.diskHistory,
                ceiling: 100
            )
            MetricCard(
                title: "Network",
                identifier: "Network",
                value: snapshot.map { Format.rate($0.network.rxBps + $0.network.txBps) } ?? "--",
                detail: snapshot.map { "↓ \(Format.rate($0.network.rxBps))  ↑ \(Format.rate($0.network.txBps))" } ?? "",
                history: model.networkHistory,
                ceiling: nil
            )
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 28)
        .overlay(alignment: .bottomLeading) {
            if let snapshot {
                Text("\(Self.shortHost(snapshot.host)) · \(snapshot.cores) cores · up \(Format.uptime(snapshot.uptimeSeconds)) · load \(Format.load(snapshot.load.one))")
                    .font(.system(size: 9))
                    .foregroundColor(.white.opacity(0.35))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("SystemFooter")
            }
        }
    }
}

struct MetricCard: View {
    let title: String
    let identifier: String
    let value: String
    let detail: String
    let history: [Double]
    let ceiling: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(.white.opacity(0.45))
            Text(value)
                .font(.system(size: 19, weight: .semibold).monospacedDigit())
                .foregroundColor(.white.opacity(0.95))
                .accessibilityIdentifier(identifier + "Value")
            Text(detail)
                .font(.system(size: 9))
                .foregroundColor(.white.opacity(0.4))
                .lineLimit(1)
            SparklineView(values: history, ceiling: ceiling)
                .frame(height: 24)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier + "Card")
    }
}

struct SparklineView: View {
    let values: [Double]
    let ceiling: Double?

    var body: some View {
        GeometryReader { geometry in
            Path { path in
                let points = Sparkline.points(values: values, in: geometry.size, ceiling: ceiling)
                guard let first = points.first else { return }
                path.move(to: first)
                for point in points.dropFirst() {
                    path.addLine(to: point)
                }
            }
            .stroke(Color.accentColor.opacity(0.85), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
    }
}

// MARK: - Now playing

struct NowPlayingTab: View {
    let model: AppModel
    /// Bumped on every model change. AppModel is a class, so without a changing value
    /// SwiftUI sees identical inputs and skips re-evaluating this view.
    let revision: UInt64
    let actions: DeckActions

    var body: some View {
        let playing = model.nowPlaying
        return HStack(spacing: 14) {
            artwork(for: playing)
            VStack(alignment: .leading, spacing: 6) {
                Text(playing.isEmpty ? "Nothing playing" : playing.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white.opacity(0.95))
                    .lineLimit(1)
                    .accessibilityIdentifier("TrackTitle")
                Text(playing.isEmpty ? "Start something in Music, Spotify or a browser" : playing.artist)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1)
                    .accessibilityIdentifier("TrackArtist")

                progress(playing)

                HStack(spacing: 12) {
                    transport("backward.fill", identifier: "MediaPrevious", label: "Previous") {
                        actions.media(.previous)
                    }
                    transport(playing.isPlaying ? "pause.fill" : "play.fill", identifier: "MediaToggle", label: playing.isPlaying ? "Pause" : "Play") {
                        actions.media(.toggle)
                    }
                    transport("forward.fill", identifier: "MediaNext", label: "Next") {
                        actions.media(.next)
                    }
                    Spacer()
                    Button(action: actions.refreshMedia) {
                        Text("Music/Spotify")
                            .font(.system(size: 9))
                            .foregroundColor(.white.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("MediaRefresh")
                    .accessibilityLabel("Read Music or Spotify")
                }
                .padding(.top, 2)

                Text(playing.isEmpty ? "source: \(playing.source)" : "\(playing.source) · \(Format.clock(playing.elapsed)) / \(Format.clock(playing.duration))")
                    .font(.system(size: 9))
                    .foregroundColor(.white.opacity(0.3))
                    .accessibilityIdentifier("MediaSource")
            }
            Spacer(minLength: 0)
        }
        .padding(16)
    }

    private func artwork(for playing: NowPlaying) -> some View {
        Group {
            if let data = playing.artwork, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.07))
                    Image(systemName: "music.note")
                        .font(.system(size: 22))
                        .foregroundColor(.white.opacity(0.35))
                }
            }
        }
        .frame(width: 84, height: 84)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityIdentifier("Artwork")
    }

    private func progress(_ playing: NowPlaying) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.10))
                Capsule()
                    .fill(Color.accentColor.opacity(0.85))
                    .frame(width: geometry.size.width * CGFloat(playing.progress))
            }
        }
        .frame(height: 4)
        .accessibilityIdentifier("TrackProgress")
    }

    private func transport(_ systemName: String, identifier: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))
                .frame(width: 30, height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.10)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(label)
    }
}
