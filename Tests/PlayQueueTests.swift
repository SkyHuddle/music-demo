import Foundation
import Testing
@testable import Prototype

/// Deterministic generator for shuffle tests (SplitMix64).
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Suite("Play queue")
struct PlayQueueTests {

    @Test func startSplitsHistoryCurrentAndRemaining() {
        var queue = PlayQueue<Int>()
        queue.start(items: [1, 2, 3, 4], at: 1, sourceName: "List")
        #expect(queue.currentItem == 2)
        #expect(queue.history.map(\.item) == [1])
        #expect(queue.remaining.map(\.item) == [3, 4])
        #expect(queue.sourceName == "List")
    }

    @Test func emptyStartHasNoCurrent() {
        var queue = PlayQueue<Int>()
        queue.start(items: [], at: 0)
        #expect(queue.currentItem == nil)
        #expect(!queue.hasNext())
        #expect(queue.advance() == nil)
    }

    @Test func upNextPlaysBeforeRemainingAndSurvivesNewList() {
        var queue = PlayQueue<Int>()
        queue.start(items: [1, 2, 3], at: 0)
        queue.addToQueue(10)
        queue.addToQueue(11)
        queue.playNext(9)
        #expect(queue.upNext.map(\.item) == [9, 10, 11])
        #expect(queue.advance() == 9)
        // Starting another list must not discard the user's Up Next.
        queue.start(items: [20, 21], at: 0, sourceName: "Other")
        #expect(queue.currentItem == 20)
        #expect(queue.upNext.map(\.item) == [10, 11])
        #expect(queue.advance() == 10)
        #expect(queue.advance() == 11)
        #expect(queue.advance() == 21)
        #expect(queue.advance() == nil)
        #expect(queue.currentItem == 21) // unchanged at the end
    }

    @Test func clearUpNext() {
        var queue = PlayQueue<Int>()
        queue.start(items: [1, 2], at: 0)
        queue.addToQueue(5)
        queue.clearUpNext()
        #expect(queue.upNext.isEmpty)
        #expect(queue.advance() == 2)
    }

    @Test func retreatReturnsCurrentToItsSection() {
        var queue = PlayQueue<Int>()
        queue.start(items: [1, 2, 3], at: 0)
        queue.addToQueue(7)
        #expect(queue.advance() == 7)
        #expect(queue.retreat() == 1)
        #expect(queue.upNext.map(\.item) == [7])      // the user-added song goes back to Up Next
        #expect(queue.remaining.map(\.item) == [2, 3])
        #expect(queue.retreat() == nil)               // nothing before the first
        #expect(queue.advance() == 7)
        #expect(queue.advance() == 2)
        #expect(queue.retreat() == 7)
        #expect(queue.remaining.map(\.item) == [2, 3])
    }

    @Test func skippingPredicate() {
        var queue = PlayQueue<Int>()
        queue.start(items: [2, 3, 5, 6, 7], at: 0)
        let skipOdd: (Int) -> Bool = { $0 % 2 != 0 }
        #expect(queue.hasNext(skipping: skipOdd))
        #expect(queue.advance(skipping: skipOdd) == 6)
        #expect(!queue.hasNext(skipping: skipOdd))
        #expect(queue.advance(skipping: skipOdd) == nil)
        #expect(queue.currentItem == 6)
        #expect(queue.retreat(skipping: skipOdd) == 2)
        #expect(queue.remaining.map(\.item) == [3, 5, 6, 7])
    }

    @Test func jumpToUpcomingEntry() {
        var queue = PlayQueue<Int>()
        queue.start(items: [1, 2, 3, 4], at: 0)
        let target = queue.remaining[1].id // item 3
        #expect(queue.jump(toEntry: target) == 3)
        #expect(queue.history.map(\.item) == [1, 2])
        #expect(queue.remaining.map(\.item) == [4])
        #expect(queue.jump(toEntry: 999) == nil)
    }

    @Test func editingUpNextAndRemaining() {
        var queue = PlayQueue<Int>()
        queue.start(items: [1, 2, 3, 4, 5], at: 0)
        queue.moveRemaining(fromOffsets: IndexSet(integer: 3), toOffset: 0)   // 5 to the front
        #expect(queue.remaining.map(\.item) == [5, 2, 3, 4])
        queue.removeRemaining(atOffsets: IndexSet([1, 2]))
        #expect(queue.remaining.map(\.item) == [5, 4])
        queue.addToQueue(8)
        queue.addToQueue(9)
        queue.moveUpNext(fromOffsets: IndexSet(integer: 0), toOffset: 2)
        #expect(queue.upNext.map(\.item) == [9, 8])
        queue.removeUpNext(atOffsets: IndexSet(integer: 0))
        #expect(queue.upNext.map(\.item) == [8])
    }

    @Test func repeatAllStartsANewPass() {
        var queue = PlayQueue<Int>()
        queue.repeatMode = .all
        queue.start(items: [1, 2], at: 0)
        #expect(queue.advance() == 2)
        #expect(queue.hasNext())
        #expect(queue.advance() == 1)
        #expect(queue.advance() == 2)
    }

    @Test func repeatModeCycles() {
        #expect(RepeatMode.off.next == .all)
        #expect(RepeatMode.all.next == .one)
        #expect(RepeatMode.one.next == .off)
    }

    @Test func removeAndMoveHelpers() {
        var array = [0, 1, 2, 3, 4]
        array.moveElements(fromOffsets: IndexSet([0, 1]), toOffset: 5)
        #expect(array == [2, 3, 4, 0, 1])
        array.moveElements(fromOffsets: IndexSet(integer: 4), toOffset: 0)
        #expect(array == [1, 2, 3, 4, 0])
        array.removeElements(atOffsets: IndexSet([0, 4, 99]))
        #expect(array == [2, 3, 4])
    }
}

@Suite("Shuffle")
struct ShuffleTests {

    @Test func fisherYatesIsAPermutation() {
        var generator = SeededGenerator(state: 42)
        let input = Array(0..<50)
        let shuffled = Shuffle.fisherYates(input, using: &generator)
        #expect(shuffled.sorted() == input)
        #expect(shuffled != input)
    }

    @Test func fisherYatesIsDeterministicForASeed() {
        var a = SeededGenerator(state: 7)
        var b = SeededGenerator(state: 7)
        #expect(Shuffle.fisherYates(Array(0..<20), using: &a) == Shuffle.fisherYates(Array(0..<20), using: &b))
        var c = SeededGenerator(state: 1)
        #expect(Shuffle.fisherYates([Int](), using: &c).isEmpty)
        #expect(Shuffle.fisherYates([5], using: &c) == [5])
    }

    @Test func noRepeatsUntilTheListCompletes() {
        var generator = SeededGenerator(state: 99)
        var queue = PlayQueue<Int>()
        queue.setShuffle(true, using: &generator)
        queue.start(items: Array(0..<12), at: 4, using: &generator)
        var played = [queue.currentItem!]
        while let next = queue.advance(using: &generator) {
            played.append(next)
        }
        #expect(played.count == 12)
        #expect(Set(played).count == 12)
        #expect(played.first == 4)
    }

    @Test func repeatAllReshufflesEachPassWithoutRepeatsWithinAPass() {
        var generator = SeededGenerator(state: 3)
        var queue = PlayQueue<Int>()
        queue.repeatMode = .all
        queue.setShuffle(true, using: &generator)
        queue.start(items: Array(0..<6), at: 0, using: &generator)
        var firstPass = [queue.currentItem!]
        for _ in 0..<5 { firstPass.append(queue.advance(using: &generator)!) }
        var secondPass: [Int] = []
        for _ in 0..<6 { secondPass.append(queue.advance(using: &generator)!) }
        #expect(Set(firstPass).count == 6)
        #expect(Set(secondPass).count == 6)
    }

    @Test func shuffleOnlyTouchesTheUnplayedRemainderAndOffRestoresOrder() {
        var generator = SeededGenerator(state: 11)
        var queue = PlayQueue<Int>()
        queue.start(items: Array(0..<10), at: 3, using: &generator)
        queue.setShuffle(true, using: &generator)
        #expect(queue.history.map(\.item) == [0, 1, 2])
        #expect(queue.currentItem == 3)
        #expect(Set(queue.remaining.map(\.item)) == Set(4..<10))
        queue.reshuffle(using: &generator)
        #expect(Set(queue.remaining.map(\.item)) == Set(4..<10))
        queue.setShuffle(false, using: &generator)
        #expect(queue.remaining.map(\.item) == Array(4..<10))
    }
}

@Suite("Previous button rule")
struct PreviousRuleTests {

    @Test func restartsAfterThreeSeconds() {
        #expect(PreviousRule.action(elapsedSeconds: 3.5, hasPrevious: true) == .restartCurrent)
        #expect(PreviousRule.action(elapsedSeconds: 120, hasPrevious: true) == .restartCurrent)
    }

    @Test func goesBackWithinThreeSeconds() {
        #expect(PreviousRule.action(elapsedSeconds: 0, hasPrevious: true) == .previousTrack)
        #expect(PreviousRule.action(elapsedSeconds: 3, hasPrevious: true) == .previousTrack)
    }

    @Test func restartsWhenThereIsNothingBefore() {
        #expect(PreviousRule.action(elapsedSeconds: 1, hasPrevious: false) == .restartCurrent)
    }
}
