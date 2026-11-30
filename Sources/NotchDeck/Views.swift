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
    var seek: (Double) -> Void
    var allowPlayers: () -> Void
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
            ZStack {
                Circle().stroke(Color.white.opacity(0.16), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: CGFloat(min(1, max(0.02, (model.snapshot?.cpu.busy ?? 0) / 100))))
                    .stroke(
                        LinearGradient(colors: Palette.cpu, startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 12, height: 12)
            Text(cpu)
                .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundColor(.white)
                .accessibilityIdentifier("CollapsedCPU")
            Rectangle()
                .fill(Color.white.opacity(0.18))
                .frame(width: 1, height: 12)
            Image(systemName: glyph)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(model.nowPlaying.isPlaying ? Palette.network[0] : .white.opacity(0.7))
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            Capsule(style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.10, green: 0.11, blue: 0.16), Color.black],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6))
        )
        .contentShape(Capsule())
        .onTapGesture { actions.open() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("DeckOpen")
        .accessibilityLabel("Open NotchDeck")
        .accessibilityValue(cpu)
    }
}

// MARK: - Shared design pieces

/// System blur behind the panel (the real macOS material, not a flat fill).
struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }
}

enum Palette {
    static let cpu = [Color(red: 0.36, green: 0.84, blue: 1.0), Color(red: 0.30, green: 0.50, blue: 1.0)]
    static let memory = [Color(red: 0.86, green: 0.50, blue: 1.0), Color(red: 1.0, green: 0.42, blue: 0.62)]
    static let disk = [Color(red: 1.0, green: 0.78, blue: 0.36), Color(red: 1.0, green: 0.52, blue: 0.30)]
    static let network = [Color(red: 0.42, green: 0.95, blue: 0.62), Color(red: 0.20, green: 0.78, blue: 0.80)]
}

// MARK: - Expanded

struct ExpandedDeck: View {
    let model: AppModel
    /// Bumped on every model change. AppModel is a class, so without a changing value
    /// SwiftUI sees identical inputs and skips re-evaluating this view.
    let revision: UInt64
    let actions: DeckActions

    private var artworkImage: NSImage? {
        guard model.state.selectedTab == .nowPlaying, let data = model.nowPlaying.artwork else { return nil }
        return NSImage(data: data)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(backdrop)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.04)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.8
                )
        )
        .accessibilityIdentifier("DeckPanel")
    }

    /// Blur material, with the cover art blurred over it on the Now Playing tab.
    private var backdrop: some View {
        ZStack {
            VisualEffectBlur()
            Color.black.opacity(0.58)
            if let image = artworkImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .scaleEffect(1.5)
                    .blur(radius: 38)
                    .saturation(1.5)
                    .opacity(0.9)
                LinearGradient(colors: [Color.black.opacity(0.10), Color.black.opacity(0.50)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                LinearGradient(colors: [Color(red: 0.20, green: 0.28, blue: 0.62).opacity(0.55),
                                        Color(red: 0.42, green: 0.18, blue: 0.55).opacity(0.30)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("NotchDeck")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.7))
                .accessibilityIdentifier("DeckTitle")

            Spacer(minLength: 8)

            HStack(spacing: 2) {
                ForEach(DeckState.Tab.allCases, id: \.rawValue) { tab in
                    TabButton(
                        title: tab.title,
                        symbol: tab == .system ? "gauge.medium" : "music.note",
                        identifier: tab == .system ? "TabSystem" : "TabNowPlaying",
                        isSelected: model.state.selectedTab == tab
                    ) {
                        actions.select(tab)
                    }
                }
            }
            .padding(3)
            .background(Capsule().fill(Color.white.opacity(0.10)))

            Button(action: actions.close) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white.opacity(0.7))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(0.10)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("DeckClose")
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 4)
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
    let symbol: String
    let identifier: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
            }
            .foregroundColor(isSelected ? .white : .white.opacity(0.55))
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(Capsule().fill(isSelected ? Color.white.opacity(0.22) : Color.clear))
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
        return first.count > 18 ? String(first.prefix(17)) + "\u{2026}" : first
    }

    var body: some View {
        let snapshot = model.snapshot
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                MetricRing(
                    title: "CPU", identifier: "CPU",
                    fraction: snapshot.map { $0.cpu.busy / 100 } ?? 0,
                    value: snapshot.map { Format.percent($0.cpu.busy) } ?? "--",
                    detail: snapshot.map { "user \(Format.percent($0.cpu.user)) \u{00B7} sys \(Format.percent($0.cpu.system))" } ?? "waiting for a sample",
                    colors: Palette.cpu
                )
                MetricRing(
                    title: "Memory", identifier: "Memory",
                    fraction: snapshot?.memory.usedFraction ?? 0,
                    value: snapshot.map { Format.percentFraction($0.memory.usedFraction) } ?? "--",
                    detail: snapshot.map { "\(Format.bytes($0.memory.used)) of \(Format.bytes($0.memory.total))" } ?? "",
                    colors: Palette.memory
                )
                MetricRing(
                    title: "Disk", identifier: "Disk",
                    fraction: snapshot?.disk.usedFraction ?? 0,
                    value: snapshot.map { Format.percentFraction($0.disk.usedFraction) } ?? "--",
                    detail: snapshot.map { "\(Format.bytes($0.disk.free)) free" } ?? "",
                    colors: Palette.disk
                )
                MetricTrend(
                    title: "Network", identifier: "Network",
                    value: snapshot.map { Format.rate($0.network.rxBps + $0.network.txBps) } ?? "--",
                    detail: snapshot.map { "\u{2193} \(Format.rate($0.network.rxBps))  \u{2191} \(Format.rate($0.network.txBps))" } ?? "",
                    history: model.networkHistory,
                    colors: Palette.network
                )
            }
            if let snapshot {
                Text("\(Self.shortHost(snapshot.host)) \u{00B7} \(snapshot.cores) cores \u{00B7} up \(Format.uptime(snapshot.uptimeSeconds)) \u{00B7} load \(Format.load(snapshot.load.one))")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .accessibilityIdentifier("SystemFooter")
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 12)
    }
}

/// A gauge ring with the reading inside it and the label and detail beneath.
struct MetricRing: View {
    let title: String
    let identifier: String
    let fraction: Double
    let value: String
    let detail: String
    let colors: [Color]

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.10), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: CGFloat(min(1, max(0.001, fraction))))
                    .stroke(
                        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                Text(value)
                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .accessibilityIdentifier(identifier + "Value")
            }
            .frame(width: 66, height: 66)
            VStack(spacing: 1) {
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .kerning(0.8)
                    .foregroundColor(colors[0].opacity(0.95))
                Text(detail)
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier + "Card")
    }
}

/// Same footprint as a ring, drawn as a smooth filled trend for a value with no natural ceiling.
struct MetricTrend: View {
    let title: String
    let identifier: String
    let value: String
    let detail: String
    let history: [Double]
    let colors: [Color]

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07))
                SmoothArea(values: history, colors: colors)
                    .padding(.horizontal, 4)
                    .padding(.bottom, 4)
                Text(value)
                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .padding(.bottom, 26)
                    .accessibilityIdentifier(identifier + "Value")
            }
            .frame(height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(spacing: 1) {
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .kerning(0.8)
                    .foregroundColor(colors[0].opacity(0.95))
                Text(detail)
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier + "Card")
    }
}

struct SmoothArea: View {
    let values: [Double]
    let colors: [Color]

    var body: some View {
        GeometryReader { geometry in
            let points = Sparkline.points(values: values, in: geometry.size, ceiling: nil)
            ZStack {
                Path { path in
                    guard let first = points.first, let last = points.last else { return }
                    path.move(to: CGPoint(x: first.x, y: geometry.size.height))
                    path.addLine(to: first)
                    for point in points.dropFirst() { path.addLine(to: point) }
                    path.addLine(to: CGPoint(x: last.x, y: geometry.size.height))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [colors[0].opacity(0.45), colors[1].opacity(0.02)],
                                     startPoint: .top, endPoint: .bottom))
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: first)
                    for point in points.dropFirst() { path.addLine(to: point) }
                }
                .stroke(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

// MARK: - Now playing

/// Filled hump profile that rides on top of the played bar: a few broad, soft hills of
/// slowly varying height, like the wavy played area of Android media players.
/// Decorative motion driven by the clock. It is NOT an analysis of the audio.
struct HumpArea: Shape {
    var phase: Double
    var height: CGFloat
    var wavelength: CGFloat = 140
    /// Where the flat bar's top edge sits inside `rect`.
    var baseline: CGFloat

    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(phase, height) }
        set { phase = newValue.first; height = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = max(1, rect.width)
        path.move(to: CGPoint(x: 0, y: baseline))
        var x: CGFloat = 0
        while x <= width {
            let edge: CGFloat = min(1, min(x, width - x) / 22)
            let taper: CGFloat = edge * edge * (3 - 2 * edge)
            let hill: CGFloat = 0.5 + 0.5 * sin(x / wavelength * 2 * .pi - CGFloat(phase))
            let vary: CGFloat = 0.62 + 0.38 * sin(x / 190 * 2 * .pi - CGFloat(phase) * 0.4 + 1.2)
            path.addLine(to: CGPoint(x: x, y: baseline - height * hill * vary * taper))
            x += 1
        }
        path.addLine(to: CGPoint(x: width, y: baseline + 4))
        path.addLine(to: CGPoint(x: 0, y: baseline + 4))
        path.closeSubpath()
        return path
    }
}

/// Decorative wavy line shape. The wave is NOT an analysis of the audio.
/// Broad humps whose height slowly varies along the line and tapers at both ends,
/// like the wavy progress in Android and Material media players.
struct WavyLine: Shape {
    var phase: Double
    var amplitude: CGFloat
    var wavelength: CGFloat = 30

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midY = rect.midY
        let width = max(1, rect.width)
        var x: CGFloat = 0
        var first = true
        while x <= width {
            let edge: CGFloat = min(1, min(x, width - x) / 14)
            let taper: CGFloat = edge * edge * (3 - 2 * edge)
            let drift: CGFloat = 0.7 + 0.3 * sin(x / 70 * 2 * .pi - CGFloat(phase) * 0.35)
            let wave: CGFloat = sin(x / wavelength * 2 * .pi - CGFloat(phase))
            let point = CGPoint(x: x, y: midY + wave * amplitude * taper * drift)
            if first { path.move(to: point); first = false } else { path.addLine(to: point) }
            x += 1.5
        }
        return path
    }
}

/// Native-style scrubber: thin track that thickens on hover, with a thumb you can drag to seek.
struct Scrubber: View {
    let progress: Double
    let duration: Double
    let isPlaying: Bool
    let onSeek: (Double) -> Void

    @State private var dragging: Double?
    @State private var hovering = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying)) { context in
            let phase = isPlaying ? context.date.timeIntervalSinceReferenceDate * 1.3 : 0
            GeometryReader { geometry in
                let width = max(1, geometry.size.width)
                let shown = dragging ?? progress
                let x = width * CGFloat(min(1, max(0, shown)))
                let active = hovering || dragging != nil
                let bar: CGFloat = 9
                let mid: CGFloat = 20
                ZStack(alignment: .topLeading) {
                    // Remaining part of the track: a thinner, translucent rounded bar.
                    Capsule().fill(Color.white.opacity(0.30))
                        .frame(width: max(0, width - x), height: 5)
                        .offset(x: x, y: mid - 2.5)
                    // Played part: one solid shape. The bar and the hills are drawn opaque and
                    // faded together as a group, so no seam shows where they overlap.
                    ZStack(alignment: .topLeading) {
                        Capsule().fill(Color.white)
                            .frame(width: max(bar, x), height: bar)
                            .offset(y: mid - bar / 2)
                        HumpArea(phase: phase, height: isPlaying ? (active ? 15 : 13) : 0, baseline: 8)
                            .fill(Color.white)
                            .frame(width: max(1, x), height: 8)
                            .offset(y: mid - bar / 2 - 8 + 1)
                            .animation(.easeInOut(duration: 0.45), value: isPlaying)
                    }
                    .compositingGroup()
                    .opacity(0.92)
                    Circle()
                        .fill(Color.white)
                        .frame(width: active ? 22 : 19, height: active ? 22 : 19)
                        .shadow(color: .black.opacity(0.25), radius: 3)
                        .offset(x: x - (active ? 11 : 9.5), y: mid - (active ? 11 : 9.5))
                }
                .frame(width: width, height: 40, alignment: .topLeading)
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: active)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            dragging = Double(min(1, max(0, value.location.x / width)))
                        }
                        .onEnded { value in
                            let fraction = Double(min(1, max(0, value.location.x / width)))
                            dragging = nil
                            if duration > 0 { onSeek(fraction * duration) }
                        }
                )
            }
        }
        .frame(height: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("TrackProgress")
        .accessibilityLabel("Track position")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }
}

struct NowPlayingTab: View {
    let model: AppModel
    /// Bumped on every model change. AppModel is a class, so without a changing value
    /// SwiftUI sees identical inputs and skips re-evaluating this view.
    let revision: UInt64
    let actions: DeckActions

    var body: some View {
        let playing = model.nowPlaying
        return VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(playing.isEmpty ? "Nothing playing" : playing.title)
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .accessibilityIdentifier("TrackTitle")
                    if !playing.isEmpty { PlayingBars(isPlaying: playing.isPlaying) }
                }
                Text(playing.isEmpty ? "Nothing is reporting playback yet" : playing.artist)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                    .accessibilityIdentifier("TrackArtist")
                if playing.isEmpty {
                    if MediaService.appleScriptOptIn {
                        Text("Reading Music and Spotify only. Other players are not available.")
                            .font(.system(size: 9.5, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.5))
                            .accessibilityIdentifier("PlayerHint")
                    } else {
                        Text("To show Music or Spotify, macOS will ask once to let NotchDeck control them. Nothing is requested until you press Allow.")
                            .font(.system(size: 9.5, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.5))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("PlayerHint")
                        Button(action: actions.allowPlayers) {
                            Text("Allow Music and Spotify")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.2)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("AllowPlayers")
                    }
                }

                Spacer(minLength: 2)

                Scrubber(progress: playing.progress, duration: playing.duration, isPlaying: playing.isPlaying, onSeek: actions.seek)

                HStack {
                    Text(Format.clock(playing.elapsed))
                    Spacer()
                    Text(playing.isEmpty ? "source: \(playing.source)" : "\(playing.source)")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.35))
                    .accessibilityIdentifier("MediaSource")
                    Spacer()
                    Text(Format.clock(playing.duration))
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundColor(.white.opacity(0.8))

                HStack(spacing: 36) {
                    Spacer()
                    transport("backward.fill", size: 20, identifier: "MediaPrevious", label: "Previous") {
                        actions.media(.previous)
                    }
                    Button(action: { actions.media(.toggle) }) {
                        Image(systemName: playing.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 34)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("MediaToggle")
                    .accessibilityLabel(playing.isPlaying ? "Pause" : "Play")
                    transport("forward.fill", size: 20, identifier: "MediaNext", label: "Next") {
                        actions.media(.next)
                    }
                    Spacer()
                    Button(action: actions.refreshMedia) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("MediaRefresh")
                    .accessibilityLabel("Read Music or Spotify")
                }
        }
        .padding(.horizontal, 24)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private func artwork(for playing: NowPlaying) -> some View {
        Group {
            if let data = playing.artwork, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.10))
                    Image(systemName: "music.note")
                        .font(.system(size: 26))
                        .foregroundColor(.white.opacity(0.45))
                }
            }
        }
        .frame(width: 112, height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
        .accessibilityIdentifier("Artwork")
    }

    private func transport(_ systemName: String, size: CGFloat, identifier: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(label)
    }
}

/// Small "now playing" bars like the Music app shows next to the current track.
/// Decorative motion driven by the clock, NOT by the audio signal.
struct PlayingBars: View {
    let isPlaying: Bool

    private func barHeight(_ i: Int, _ t: Double) -> CGFloat {
        if !isPlaying { return 3 }
        let speed: Double = 4.0 + Double(i) * 1.3
        let offset: Double = Double(i) * 1.7
        let wave: Double = 0.5 + 0.5 * sin(t * speed + offset)
        return CGFloat(4.0 + 8.0 * wave)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isPlaying)) { context in
            let t: Double = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: 2.5, height: barHeight(i, t))
                }
            }
            .frame(height: 13, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}
