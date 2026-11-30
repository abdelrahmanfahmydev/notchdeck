import Foundation

/// What the media bridge reports. `source` names which backend answered, so the
/// UI can be honest when nothing is playing.
public struct NowPlaying: Equatable {
    public var title: String
    public var artist: String
    public var album: String
    public var isPlaying: Bool
    public var elapsed: Double
    public var duration: Double
    public var artwork: Data?
    public var source: String

    public init(
        title: String = "",
        artist: String = "",
        album: String = "",
        isPlaying: Bool = false,
        elapsed: Double = 0,
        duration: Double = 0,
        artwork: Data? = nil,
        source: String = "none"
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.isPlaying = isPlaying
        self.elapsed = elapsed
        self.duration = duration
        self.artwork = artwork
        self.source = source
    }

    public static let empty = NowPlaying()

    public var isEmpty: Bool { title.isEmpty && artist.isEmpty }

    public var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, elapsed / duration))
    }

    /// Decode the JSON produced by the Objective-C MediaBridge.
    public static func decode(_ json: String) -> NowPlaying? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        var playing = NowPlaying()
        playing.title = object["title"] as? String ?? ""
        playing.artist = object["artist"] as? String ?? ""
        playing.album = object["album"] as? String ?? ""
        playing.isPlaying = object["playing"] as? Bool ?? false
        playing.elapsed = object["elapsed"] as? Double ?? 0
        playing.duration = object["duration"] as? Double ?? 0
        playing.source = object["source"] as? String ?? "MediaRemote"
        if let base64 = object["artwork"] as? String {
            playing.artwork = Data(base64Encoded: base64)
        }
        return playing
    }
}

/// Transport commands understood by both media backends.
public enum MediaCommand: Int32 {
    case toggle = 2
    case next = 4
    case previous = 5
}
