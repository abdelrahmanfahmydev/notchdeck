import Foundation

/// Fixed-capacity history used by the sparklines.
public struct RingBuffer<Element> {
    public let capacity: Int
    private var storage: [Element] = []

    public init(capacity: Int) {
        self.capacity = max(1, capacity)
        storage.reserveCapacity(self.capacity)
    }

    public mutating func append(_ element: Element) {
        storage.append(element)
        if storage.count > capacity {
            storage.removeFirst(storage.count - capacity)
        }
    }

    public var values: [Element] { storage }
    public var latest: Element? { storage.last }
    public var count: Int { storage.count }
    public var isFull: Bool { storage.count >= capacity }

    public mutating func removeAll() {
        storage.removeAll(keepingCapacity: true)
    }
}
