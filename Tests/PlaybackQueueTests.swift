import Testing
@testable import Prototype

@Suite("Playback queue")
struct PlaybackQueueTests {

    @Test func emptyQueueHasNoCurrentNextOrPrevious() {
        var queue = PlaybackQueue<Int>()
        #expect(queue.current == nil)
        #expect(!queue.hasNext())
        #expect(!queue.hasPrevious())
        #expect(queue.advance() == nil)
        #expect(queue.retreat() == nil)
    }

    @Test func replaceClampsStartIndex() {
        var queue = PlaybackQueue<Int>()
        queue.replace(with: [10, 20, 30], startingAt: 7)
        #expect(queue.current == 30)
        queue.replace(with: [10, 20, 30], startingAt: -3)
        #expect(queue.current == 10)
        queue.replace(with: [], startingAt: 0)
        #expect(queue.current == nil)
    }

    @Test func advanceAndRetreat() {
        var queue = PlaybackQueue(items: [1, 2, 3], currentIndex: 0)
        #expect(queue.advance() == 2)
        #expect(queue.advance() == 3)
        #expect(queue.advance() == nil)      // at the end: cursor unchanged
        #expect(queue.current == 3)
        #expect(queue.retreat() == 2)
        #expect(queue.retreat() == 1)
        #expect(queue.retreat() == nil)      // at the start: cursor unchanged
        #expect(queue.current == 1)
    }

    @Test func skippingPredicate() {
        // Odd numbers stand in for "not embeddable".
        var queue = PlaybackQueue(items: [2, 3, 5, 6, 7], currentIndex: 0)
        let skipOdd: (Int) -> Bool = { $0 % 2 != 0 }
        #expect(queue.hasNext(skipping: skipOdd))
        #expect(queue.advance(skipping: skipOdd) == 6)
        #expect(!queue.hasNext(skipping: skipOdd))
        #expect(queue.advance(skipping: skipOdd) == nil)
        #expect(queue.current == 6)
        #expect(queue.retreat(skipping: skipOdd) == 2)
    }

    @Test func invalidInitialIndexMeansNoCurrent() {
        let queue = PlaybackQueue(items: [1, 2], currentIndex: 5)
        #expect(queue.current == nil)
        #expect(queue.nextIndex() == 0) // "next" from nothing is the first item
    }

    @Test func controllerSkipPredicateUsesAPIEmbeddable() {
        let ok = VideoItem(id: "a", title: "", channelTitle: "", embeddable: true)
        let unknown = VideoItem(id: "b", title: "", channelTitle: "", embeddable: nil)
        let blocked = VideoItem(id: "c", title: "", channelTitle: "", embeddable: false)
        #expect(!PlayerController.skipInQueue(ok))
        #expect(!PlayerController.skipInQueue(unknown))
        #expect(PlayerController.skipInQueue(blocked))
    }
}
