import AppKit
import Foundation
import MediaBridge
import NotchDeckCore

private func mediaTrampoline(_ json: UnsafePointer<CChar>?, _ context: UnsafeMutableRawPointer?) {
    guard let json, let context else { return }
    let service = Unmanaged<MediaService>.fromOpaque(context).takeUnretainedValue()
    service.ingest(String(cString: json))
}

/// Bridges the Objective-C MediaRemote shim to Swift, with an AppleScript
/// fallback for Music and Spotify that only runs when asked.
final class MediaService {
    /// Generated cover art for demo runs only (a gradient with soft circles). Never shown
    /// for a real track.
    static func demoArtwork() -> Data? {
        let size = NSSize(width: 240, height: 240)
        let image = NSImage(size: size)
        image.lockFocus()
        NSGradient(colors: [
            NSColor(calibratedRed: 0.98, green: 0.36, blue: 0.45, alpha: 1),
            NSColor(calibratedRed: 0.55, green: 0.28, blue: 0.95, alpha: 1),
            NSColor(calibratedRed: 0.16, green: 0.45, blue: 0.98, alpha: 1)
        ])?.draw(in: NSRect(origin: .zero, size: size), angle: 315)
        NSColor(calibratedRed: 1, green: 0.85, blue: 0.4, alpha: 0.85).setFill()
        NSBezierPath(ovalIn: NSRect(x: 120, y: 120, width: 90, height: 90)).fill()
        NSColor(calibratedWhite: 1, alpha: 0.18).setFill()
        NSBezierPath(ovalIn: NSRect(x: 20, y: 30, width: 130, height: 130)).fill()
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    private var onUpdate: ((NowPlaying) -> Void)?
    private var started = false
    private var last: NowPlaying?
    private let demo = ProcessInfo.processInfo.environment["NOTCHDECK_DEMO"] == "1"

    func start(onUpdate: @escaping (NowPlaying) -> Void) {
        self.onUpdate = onUpdate
        if demo {
            let track = NowPlaying(
                title: "Demo Track",
                artist: "NotchDeck",
                album: "CI",
                isPlaying: true,
                elapsed: 42,
                duration: 180,
                artwork: MediaService.demoArtwork(),
                source: "demo"
            )
            last = track
            onUpdate(track)
            return
        }
        guard !started else { return }
        started = true
        nd_media_start(mediaTrampoline, Unmanaged.passUnretained(self).toOpaque())
        startPolling()
    }

    private var pollTimer: Timer?

    /// Called when the user presses "Allow Music and Spotify". Remembers the choice and
    /// reads once; macOS shows its own one-time Automation prompt only now.
    func allowPlayerControl() {
        MediaService.appleScriptOptIn = true
        refreshViaAppleScript()
        startPolling()
    }

    /// Polls running Music or Spotify every 3 s, only after the user opted in, only while
    /// MediaRemote is not already reporting a playing track.
    func startPolling() {
        guard MediaService.appleScriptOptIn, !demo, pollTimer == nil else { return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            guard let self, let last = self.last else { self.refreshViaAppleScript(); return }
            if last.source == "MediaRemote" && last.isPlaying { return }
            self.refreshViaAppleScript()
        }
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        guard started else { return }
        started = false
        nd_media_stop()
    }

    /// Jump to a position. Demo mode just moves the demo clock; otherwise MediaRemote
    /// is asked, with AppleScript for Music or Spotify when MediaRemote is not answering.
    func seek(to seconds: Double) {
        if demo {
            if var track = last {
                track.elapsed = seconds
                last = track
                onUpdate?(track)
            }
            return
        }
        nd_media_seek(seconds)
        if let source = last?.source, source == "Music" || source == "Spotify" {
            let script = "tell application \"\(source)\" to set player position to \(seconds)"
            var error: NSDictionary?
            _ = NSAppleScript(source: script)?.executeAndReturnError(&error)
        }
    }

    func send(_ command: MediaCommand) {
        if demo { return }
        nd_media_send(command.rawValue)
    }

    func refresh() {
        if demo { return }
        nd_media_refresh()
    }

    /// Explicit fallback for players MediaRemote does not report.
    func refreshViaAppleScript() {
        guard let playing = MediaService.appleScriptNowPlaying() else {
            onUpdate?(NowPlaying(source: "none"))
            return
        }
        last = playing
        onUpdate?(playing)
    }

    fileprivate func ingest(_ json: String) {
        guard let playing = NowPlaying.decode(json) else { return }
        if playing.isEmpty && playing.source == "MediaRemote" {
            onUpdate?(NowPlaying(source: "none"))
            return
        }
        last = playing
        onUpdate?(playing)
    }

    /// Opt-in switch, stored by the user pressing "Allow Music and Spotify". Off by default,
    /// so no Automation prompt can appear before the panel has explained it.
    static var appleScriptOptIn: Bool {
        get { UserDefaults.standard.bool(forKey: "NotchDeck.appleScriptOptIn") }
        set { UserDefaults.standard.set(newValue, forKey: "NotchDeck.appleScriptOptIn") }
    }

    private static func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// Asks only players that are already running, so it never launches Music or Spotify.
    /// Never touches System Events.
    static func appleScriptNowPlaying() -> NowPlaying? {
        var blocks: [String] = []
        if isRunning("com.apple.Music") {
            blocks.append("""
            tell application "Music"
                if player state is playing then return "Music|" & name of current track & "|" & artist of current track & "|" & (player position as string) & "|" & (duration of current track as string)
            end tell
            """)
        }
        if isRunning("com.spotify.client") {
            blocks.append("""
            tell application "Spotify"
                if player state is playing then return "Spotify|" & name of current track & "|" & artist of current track & "|" & (player position as string) & "|" & ((duration of current track) / 1000 as string)
            end tell
            """)
        }
        if blocks.isEmpty { return nil }
        let script = blocks.joined(separator: "\n") + "\nreturn \"\""
        var error: NSDictionary?
        guard let appleScript = NSAppleScript(source: script) else { return nil }
        let result = appleScript.executeAndReturnError(&error)
        guard error == nil, let text = result.stringValue, !text.isEmpty else { return nil }
        let fields = text.components(separatedBy: "|")
        guard fields.count >= 5 else { return nil }
        return NowPlaying(
            title: fields[1],
            artist: fields[2],
            album: "",
            isPlaying: true,
            elapsed: Double(fields[3]) ?? 0,
            duration: Double(fields[4]) ?? 0,
            artwork: nil,
            source: fields[0]
        )
    }
}
