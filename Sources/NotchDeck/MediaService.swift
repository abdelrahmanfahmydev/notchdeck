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
    }

    func stop() {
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

    static func appleScriptNowPlaying() -> NowPlaying? {
        let script = """
        set output to ""
        tell application "System Events"
            if exists (process "Music") then
                tell application "Music"
                    if player state is playing then
                        set output to "Music|" & name of current track & "|" & artist of current track & "|" & (player position as string) & "|" & (duration of current track as string)
                    end if
                end tell
            end if
            if output is "" and exists (process "Spotify") then
                tell application "Spotify"
                    if player state is playing then
                        set output to "Spotify|" & name of current track & "|" & artist of current track & "|" & (player position as string) & "|" & (duration of current track as string)
                    end if
                end tell
            end if
        end tell
        return output
        """
        var error: NSDictionary?
        guard let appleScript = NSAppleScript(source: script) else { return nil }
        let result = appleScript.executeAndReturnError(&error)
        guard error == nil, let text = result.stringValue, !text.isEmpty else { return nil }
        let parts = text.components(separatedBy: "|")
        guard parts.count >= 5 else { return nil }
        return NowPlaying(
            title: parts[1],
            artist: parts[2],
            album: "",
            isPlaying: true,
            elapsed: Double(parts[3]) ?? 0,
            duration: Double(parts[4]) ?? 0,
            artwork: nil,
            source: parts[0]
        )
    }
}
