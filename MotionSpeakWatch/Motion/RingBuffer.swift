import Foundation

/// Fixed-capacity circular buffer backed by a preallocated array.
/// Appending is O(1) and never grows the underlying storage, so the live pipeline's
/// 3-second motion window has a constant memory footprint.
struct RingBuffer<Element> {
    private var storage: ContiguousArray<Element?>
    /// Index the next append writes to.
    private var head = 0
    private(set) var count = 0
    let capacity: Int

    init(capacity: Int) {
        precondition(capacity > 0, "RingBuffer capacity must be positive")
        self.capacity = capacity
        storage = ContiguousArray(repeating: nil, count: capacity)
    }

    var isFull: Bool { count == capacity }
    var isEmpty: Bool { count == 0 }

    /// Appends an element, overwriting the oldest one once the buffer is full.
    mutating func append(_ element: Element) {
        storage[head] = element
        head = (head + 1) % capacity
        if count < capacity { count += 1 }
    }

    /// Element at logical position `index`, where 0 is the oldest element.
    subscript(index: Int) -> Element {
        precondition(index >= 0 && index < count, "RingBuffer index out of range")
        let start = (head - count + capacity) % capacity
        return storage[(start + index) % capacity]!
    }

    /// All elements ordered oldest → newest.
    func snapshot() -> [Element] {
        (0..<count).map { self[$0] }
    }

    /// The newest `n` elements ordered oldest → newest (fewer if the buffer holds fewer).
    func suffix(_ n: Int) -> [Element] {
        let take = Swift.min(n, count)
        return ((count - take)..<count).map { self[$0] }
    }

    mutating func removeAll() {
        for i in storage.indices { storage[i] = nil }
        head = 0
        count = 0
    }
}
