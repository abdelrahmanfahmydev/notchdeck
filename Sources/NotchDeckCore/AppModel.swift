import Foundation

/// Observable state for the deck. Mutations are expected on the main thread;
/// the services hop to main before calling in.
public final class AppModel {
    public private(set) var state: DeckState
    public private(set) var snapshot: MetricsSnapshot?
    public private(set) var nowPlaying: NowPlaying = .empty
    public private(set) var cpuHistory: [Double] = []
    public private(set) var memoryHistory: [Double] = []
    public private(set) var networkHistory: [Double] = []
    public private(set) var diskHistory: [Double] = []

    public let historyCapacity: Int
    private let store: StateStore
    private var cpuRing: RingBuffer<Double>
    private var memoryRing: RingBuffer<Double>
    private var networkRing: RingBuffer<Double>
    private var diskRing: RingBuffer<Double>
    private var listeners: [() -> Void] = []

    public init(store: StateStore, historyCapacity: Int = 60) {
        self.store = store
        self.state = store.state
        self.historyCapacity = historyCapacity
        self.cpuRing = RingBuffer(capacity: historyCapacity)
        self.memoryRing = RingBuffer(capacity: historyCapacity)
        self.networkRing = RingBuffer(capacity: historyCapacity)
        self.diskRing = RingBuffer(capacity: historyCapacity)
    }

    /// The SwiftUI layer subscribes here.
    public func observe(_ listener: @escaping () -> Void) {
        listeners.append(listener)
    }

    private func notify() {
        for listener in listeners { listener() }
    }

    public func apply(snapshot: MetricsSnapshot) {
        self.snapshot = snapshot
        cpuRing.append(snapshot.cpu.busy)
        memoryRing.append(snapshot.memory.usedFraction * 100)
        networkRing.append(snapshot.network.rxBps + snapshot.network.txBps)
        diskRing.append(snapshot.disk.usedFraction * 100)
        cpuHistory = cpuRing.values
        memoryHistory = memoryRing.values
        networkHistory = networkRing.values
        diskHistory = diskRing.values
        notify()
    }

    public func apply(nowPlaying: NowPlaying) {
        self.nowPlaying = nowPlaying
        notify()
    }

    public func select(tab: DeckState.Tab) {
        state.selectedTab = tab
        store.update { $0.selectedTab = tab }
        notify()
    }

    public func setExpanded(_ expanded: Bool) {
        state.isExpanded = expanded
        store.update { $0.isExpanded = expanded }
        notify()
    }

    public func toggleExpanded() {
        setExpanded(!state.isExpanded)
    }

    public func flush() {
        store.flush()
    }
}
