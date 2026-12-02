import Foundation

/// An ordered queue with a cursor. Pure value type; the player controller owns one.
struct PlaybackQueue<Element: Sendable>: Sendable {

    private(set) var items: [Element]
    private(set) var currentIndex: Int?

    init(items: [Element] = [], currentIndex: Int? = nil) {
        self.items = items
        if let currentIndex, items.indices.contains(currentIndex) {
            self.currentIndex = currentIndex
        } else {
            self.currentIndex = nil
        }
    }

    var isEmpty: Bool { items.isEmpty }
    var count: Int { items.count }

    var current: Element? {
        guard let currentIndex else { return nil }
        return items[currentIndex]
    }

    /// Replaces the queue and points the cursor at `index` (clamped; nil if `items` is empty).
    mutating func replace(with newItems: [Element], startingAt index: Int) {
        items = newItems
        currentIndex = newItems.isEmpty ? nil : min(max(index, 0), newItems.count - 1)
    }

    mutating func clear() {
        items = []
        currentIndex = nil
    }

    /// Index of the next element after the cursor that is not skipped, or nil.
    func nextIndex(skipping shouldSkip: (Element) -> Bool = { _ in false }) -> Int? {
        guard !items.isEmpty else { return nil }
        let start = (currentIndex ?? -1) + 1
        guard start < items.count else { return nil }
        return (start..<items.count).first { !shouldSkip(items[$0]) }
    }

    /// Index of the previous element before the cursor that is not skipped, or nil.
    func previousIndex(skipping shouldSkip: (Element) -> Bool = { _ in false }) -> Int? {
        guard let currentIndex, currentIndex > 0 else { return nil }
        return (0..<currentIndex).reversed().first { !shouldSkip(items[$0]) }
    }

    func hasNext(skipping shouldSkip: (Element) -> Bool = { _ in false }) -> Bool {
        nextIndex(skipping: shouldSkip) != nil
    }

    func hasPrevious(skipping shouldSkip: (Element) -> Bool = { _ in false }) -> Bool {
        previousIndex(skipping: shouldSkip) != nil
    }

    /// Moves the cursor forward. Returns the new current element, or nil (cursor unchanged) at the end.
    @discardableResult
    mutating func advance(skipping shouldSkip: (Element) -> Bool = { _ in false }) -> Element? {
        guard let index = nextIndex(skipping: shouldSkip) else { return nil }
        currentIndex = index
        return items[index]
    }

    /// Moves the cursor back. Returns the new current element, or nil (cursor unchanged) at the start.
    @discardableResult
    mutating func retreat(skipping shouldSkip: (Element) -> Bool = { _ in false }) -> Element? {
        guard let index = previousIndex(skipping: shouldSkip) else { return nil }
        currentIndex = index
        return items[index]
    }
}
