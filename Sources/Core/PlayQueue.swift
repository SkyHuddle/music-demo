import Foundation

enum RepeatMode: String, Codable, Sendable, CaseIterable {
    case off, all, one

    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }
}

/// One slot in the queue. `id` is unique per queue (the same song can be queued twice).
struct QueueEntry<Element: Sendable>: Identifiable, Sendable {
    let id: Int
    let item: Element
    /// Added by the user with Play Next / Add to Queue (the "Up Next" section).
    let isUserAdded: Bool
}

enum Shuffle {
    /// Classic Fisher–Yates: every permutation equally likely, each element exactly once.
    static func fisherYates<T>(_ items: [T], using generator: inout some RandomNumberGenerator) -> [T] {
        var result = items
        guard result.count > 1 else { return result }
        for i in stride(from: result.count - 1, to: 0, by: -1) {
            let j = Int.random(in: 0...i, using: &generator)
            result.swapAt(i, j)
        }
        return result
    }
}

/// What the previous button does (Apple Music convention).
enum PreviousAction: Equatable, Sendable {
    case restartCurrent, previousTrack
}

enum PreviousRule {
    /// More than this many seconds played: previous restarts the current track.
    static let restartThreshold: Double = 3

    static func action(elapsedSeconds: Double, hasPrevious: Bool) -> PreviousAction {
        if elapsedSeconds > restartThreshold || !hasPrevious { return .restartCurrent }
        return .previousTrack
    }
}

/// The play queue, as a pure value type:
///
///     history (played)  |  current  |  upNext (added by you)  |  remaining ("Then from <source>")
///
/// - Starting a new list replaces the context (history/remaining) but never the user's Up Next.
/// - Shuffle reorders only the not-yet-played remainder (Fisher–Yates), so nothing repeats until
///   the list completes; with repeat-all the whole context is reshuffled for the next pass.
struct PlayQueue<Element: Sendable>: Sendable {

    private(set) var current: QueueEntry<Element>?
    private(set) var upNext: [QueueEntry<Element>] = []
    private(set) var remaining: [QueueEntry<Element>] = []
    private(set) var history: [QueueEntry<Element>] = []
    /// The whole source list in its original order.
    private(set) var context: [QueueEntry<Element>] = []
    private(set) var sourceName: String?
    private(set) var sourceID: String?
    private(set) var isShuffled = false
    var repeatMode: RepeatMode = .off
    private var lastEntryID = 0

    init() {}

    var currentItem: Element? { current?.item }
    var isEmpty: Bool { current == nil && upNext.isEmpty && remaining.isEmpty }
    /// Everything that will play after the current entry (without a repeat-all refill).
    var upcoming: [QueueEntry<Element>] { upNext + remaining }

    private mutating func makeEntry(_ item: Element, userAdded: Bool) -> QueueEntry<Element> {
        lastEntryID += 1
        return QueueEntry(id: lastEntryID, item: item, isUserAdded: userAdded)
    }

    // MARK: Starting

    mutating func start(items: [Element], at index: Int, sourceName: String? = nil, sourceID: String? = nil) {
        var generator = SystemRandomNumberGenerator()
        start(items: items, at: index, sourceName: sourceName, sourceID: sourceID, using: &generator)
    }

    /// Plays `items[index]` now; the rest of `items` becomes the context. Up Next is kept.
    mutating func start(
        items: [Element],
        at index: Int,
        sourceName: String? = nil,
        sourceID: String? = nil,
        using generator: inout some RandomNumberGenerator
    ) {
        var entries: [QueueEntry<Element>] = []
        entries.reserveCapacity(items.count)
        for item in items {
            let entry = makeEntry(item, userAdded: false)
            entries.append(entry)
        }
        context = entries
        self.sourceName = sourceName
        self.sourceID = sourceID
        history = []
        guard !entries.isEmpty else {
            current = nil
            remaining = []
            return
        }
        let start = min(max(index, 0), entries.count - 1)
        current = entries[start]
        if isShuffled {
            var others = entries
            others.remove(at: start)
            remaining = Shuffle.fisherYates(others, using: &generator)
        } else {
            history = Array(entries[..<start])
            remaining = Array(entries[(start + 1)...])
        }
    }

    mutating func clear() {
        current = nil
        upNext = []
        remaining = []
        history = []
        context = []
        sourceName = nil
        sourceID = nil
    }

    // MARK: Moving the cursor

    func hasNext(skipping shouldSkip: (Element) -> Bool = { _ in false }) -> Bool {
        if upNext.contains(where: { !shouldSkip($0.item) }) { return true }
        if remaining.contains(where: { !shouldSkip($0.item) }) { return true }
        return repeatMode != .off && context.contains { !shouldSkip($0.item) }
    }

    func hasPrevious(skipping shouldSkip: (Element) -> Bool = { _ in false }) -> Bool {
        current != nil && history.contains { !shouldSkip($0.item) }
    }

    @discardableResult
    mutating func advance(skipping shouldSkip: (Element) -> Bool = { _ in false }) -> Element? {
        var generator = SystemRandomNumberGenerator()
        return advance(skipping: shouldSkip, using: &generator)
    }

    /// Moves to the next entry: Up Next first, then the remainder, then (repeat-all) a new pass.
    /// Returns nil and leaves the queue unchanged at the end.
    @discardableResult
    mutating func advance(
        skipping shouldSkip: (Element) -> Bool = { _ in false },
        using generator: inout some RandomNumberGenerator
    ) -> Element? {
        var copy = self
        var refilled = false
        if let current = copy.current { copy.history.append(current) }
        while let entry = copy.popUpcoming(refilled: &refilled, using: &generator) {
            if shouldSkip(entry.item) {
                copy.history.append(entry)
                continue
            }
            copy.current = entry
            self = copy
            return entry.item
        }
        return nil
    }

    private mutating func popUpcoming(
        refilled: inout Bool,
        using generator: inout some RandomNumberGenerator
    ) -> QueueEntry<Element>? {
        if !upNext.isEmpty { return upNext.removeFirst() }
        if !remaining.isEmpty { return remaining.removeFirst() }
        guard repeatMode != .off, !refilled, !context.isEmpty else { return nil }
        refilled = true
        history = []
        remaining = isShuffled ? Shuffle.fisherYates(context, using: &generator) : context
        return remaining.removeFirst()
    }

    /// Moves back to the most recently played (non-skipped) entry; the current one goes back to
    /// the front of where it came from. Nil (unchanged) if nothing was played before.
    @discardableResult
    mutating func retreat(skipping shouldSkip: (Element) -> Bool = { _ in false }) -> Element? {
        guard let current, let index = history.lastIndex(where: { !shouldSkip($0.item) }) else { return nil }
        let target = history[index]
        let skipped = Array(history[(index + 1)...])
        history.removeSubrange(index...)
        if current.isUserAdded {
            upNext.insert(current, at: 0)
            remaining.insert(contentsOf: skipped, at: 0)
        } else {
            remaining.insert(contentsOf: skipped + [current], at: 0)
        }
        self.current = target
        return target.item
    }

    /// Jumps straight to an upcoming entry (a tap in the queue). Entries passed over count as played.
    @discardableResult
    mutating func jump(toEntry id: Int) -> Element? {
        if let index = upNext.firstIndex(where: { $0.id == id }) {
            if let current { history.append(current) }
            history.append(contentsOf: upNext[..<index])
            let target = upNext[index]
            upNext.removeFirst(index + 1)
            current = target
            return target.item
        }
        if let index = remaining.firstIndex(where: { $0.id == id }) {
            if let current { history.append(current) }
            history.append(contentsOf: remaining[..<index])
            let target = remaining[index]
            remaining.removeFirst(index + 1)
            current = target
            return target.item
        }
        return nil
    }

    // MARK: Editing

    mutating func playNext(_ item: Element) {
        let entry = makeEntry(item, userAdded: true)
        upNext.insert(entry, at: 0)
    }

    mutating func addToQueue(_ item: Element) {
        let entry = makeEntry(item, userAdded: true)
        upNext.append(entry)
    }

    mutating func clearUpNext() {
        upNext = []
    }

    mutating func removeUpNext(atOffsets offsets: IndexSet) {
        upNext.removeElements(atOffsets: offsets)
    }

    mutating func moveUpNext(fromOffsets source: IndexSet, toOffset destination: Int) {
        upNext.moveElements(fromOffsets: source, toOffset: destination)
    }

    mutating func removeRemaining(atOffsets offsets: IndexSet) {
        remaining.removeElements(atOffsets: offsets)
    }

    mutating func moveRemaining(fromOffsets source: IndexSet, toOffset destination: Int) {
        remaining.moveElements(fromOffsets: source, toOffset: destination)
    }

    // MARK: Shuffle

    mutating func setShuffle(_ on: Bool) {
        var generator = SystemRandomNumberGenerator()
        setShuffle(on, using: &generator)
    }

    /// On: shuffles the not-yet-played remainder. Off: restores the remainder to source order.
    mutating func setShuffle(_ on: Bool, using generator: inout some RandomNumberGenerator) {
        guard on != isShuffled else { return }
        isShuffled = on
        if on {
            remaining = Shuffle.fisherYates(remaining, using: &generator)
        } else {
            let remainingIDs = Set(remaining.map(\.id))
            let contextIDs = Set(context.map(\.id))
            let inSourceOrder = context.filter { remainingIDs.contains($0.id) }
            let extra = remaining.filter { !contextIDs.contains($0.id) }
            remaining = inSourceOrder + extra
        }
    }

    mutating func reshuffle() {
        var generator = SystemRandomNumberGenerator()
        reshuffle(using: &generator)
    }

    mutating func reshuffle(using generator: inout some RandomNumberGenerator) {
        remaining = Shuffle.fisherYates(remaining, using: &generator)
    }
}

extension Array {
    /// Like SwiftUI's `remove(atOffsets:)`, without importing SwiftUI into pure code.
    mutating func removeElements(atOffsets offsets: IndexSet) {
        for index in offsets.sorted(by: >) where indices.contains(index) {
            remove(at: index)
        }
    }

    /// Like SwiftUI's `move(fromOffsets:toOffset:)`.
    mutating func moveElements(fromOffsets source: IndexSet, toOffset destination: Int) {
        let valid = source.sorted().filter { indices.contains($0) }
        guard !valid.isEmpty else { return }
        let moving = valid.map { self[$0] }
        let before = valid.filter { $0 < destination }.count
        removeElements(atOffsets: IndexSet(valid))
        let target = Swift.min(Swift.max(destination - before, 0), count)
        insert(contentsOf: moving, at: target)
    }
}
