import Foundation

/// Saves the deck state continuously, coalescing bursts of changes into one
/// atomic write. Reads tolerate a missing or corrupt file.
public final class StateStore {
    public let url: URL
    private let debounce: TimeInterval
    private let lock = NSLock()
    private var pending: DispatchWorkItem?
    private var current: DeckState

    public init(url: URL, debounce: TimeInterval = 0.35) {
        self.url = url
        self.debounce = debounce
        self.current = StateStore.read(from: url) ?? DeckState()
    }

    public var state: DeckState {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    /// Apply a change and schedule a debounced save.
    public func update(_ mutate: (inout DeckState) -> Void) {
        lock.lock()
        var next = current
        mutate(&next)
        current = next
        lock.unlock()
        scheduleSave()
    }

    /// Write immediately (used on quit and by the tests).
    public func flush() {
        lock.lock()
        pending?.cancel()
        pending = nil
        let snapshot = current
        lock.unlock()
        write(snapshot)
    }

    private func scheduleSave() {
        lock.lock()
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let snapshot = self.current
            self.pending = nil
            self.lock.unlock()
            self.write(snapshot)
        }
        pending = work
        lock.unlock()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + debounce, execute: work)
    }

    private func write(_ state: DeckState) {
        var stamped = state
        stamped.lastSavedAt = Date()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(stamped) else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: url, options: .atomic)
    }

    private static func read(from url: URL) -> DeckState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(DeckState.self, from: data)
    }

    /// Default location: ~/Library/Application Support/NotchDeck/state.json
    public static func defaultURL(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/Application Support/NotchDeck/state.json")
    }
}
