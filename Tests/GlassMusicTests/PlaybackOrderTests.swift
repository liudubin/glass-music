import XCTest
@testable import GlassMusic

final class PlaybackOrderTests: XCTestCase {
    func testShuffleStartsAtCurrentSongAndVisitsEveryOtherSongOnce() {
        for current in 0..<8 {
            let order = PlaybackOrder.shuffled(count: 8, currentIndex: current)
            XCTAssertEqual(order.first, current)
            XCTAssertEqual(order.count, 8)
            XCTAssertEqual(Set(order), Set(0..<8))
            XCTAssertFalse(order.dropFirst().contains(current))
        }
    }

    func testEmptyAndSingleSongQueues() {
        XCTAssertEqual(PlaybackOrder.shuffled(count: 0, currentIndex: 0), [])
        XCTAssertEqual(PlaybackOrder.shuffled(count: 1, currentIndex: 0), [0])
        XCTAssertNil(PlaybackOrder.nextStep(
            currentIndex: 0,
            count: 0,
            playMode: .shuffle,
            playOrder: [],
            orderPosition: 0
        ))
        XCTAssertEqual(PlaybackOrder.nextStep(
            currentIndex: 0,
            count: 1,
            playMode: .sequential,
            playOrder: [0],
            orderPosition: 0
        )?.index, 0)
    }

    func testInvalidRestoredIndexDoesNotLoseQueueEntries() {
        XCTAssertEqual(Set(PlaybackOrder.shuffled(count: 3, currentIndex: 99)), Set(0..<3))
    }

    func testRemovingQueueEntriesAdjustsCurrentIndex() {
        // Removing a song before the current one shifts the current index down.
        XCTAssertEqual(PlaybackOrder.currentIndexAfterRemoving(index: 0, currentIndex: 2, remainingCount: 3), 1)
        // Removing a song after the current one leaves the current index unchanged.
        XCTAssertEqual(PlaybackOrder.currentIndexAfterRemoving(index: 2, currentIndex: 0, remainingCount: 2), 0)
        // Removing the current last song clamps the index to the new last song.
        XCTAssertEqual(PlaybackOrder.currentIndexAfterRemoving(index: 2, currentIndex: 2, remainingCount: 2), 1)
        // Removing the last remaining song empties the queue.
        XCTAssertNil(PlaybackOrder.currentIndexAfterRemoving(index: 0, currentIndex: 0, remainingCount: 0))
    }

    func testRepeatOneManualNextAdvancesInsteadOfRestarting() {
        let step = PlaybackOrder.nextStep(
            currentIndex: 1,
            count: 3,
            playMode: .repeatOne,
            playOrder: [0, 1, 2],
            orderPosition: 1
        )
        XCTAssertEqual(step?.index, 2)
        XCTAssertEqual(step?.orderPosition, 2)
        let wrapped = PlaybackOrder.nextStep(
            currentIndex: 2,
            count: 3,
            playMode: .repeatOne,
            playOrder: [0, 1, 2],
            orderPosition: 2
        )
        XCTAssertEqual(wrapped?.index, 0)
    }

    func testShuffleNextUsesCurrentCursorAndWraps() {
        let order = [2, 0, 1]
        let step = PlaybackOrder.nextStep(
            currentIndex: 2,
            count: 3,
            playMode: .shuffle,
            playOrder: order,
            orderPosition: 0
        )
        XCTAssertEqual(step?.index, 0)
        XCTAssertEqual(step?.orderPosition, 1)
        let wrapped = PlaybackOrder.nextStep(
            currentIndex: 1,
            count: 3,
            playMode: .shuffle,
            playOrder: order,
            orderPosition: 2
        )
        XCTAssertEqual(wrapped?.index, 2)
        XCTAssertEqual(wrapped?.orderPosition, 0)
        XCTAssertNil(PlaybackOrder.nextStep(
            currentIndex: 0,
            count: 3,
            playMode: .shuffle,
            playOrder: [],
            orderPosition: 0
        ))
    }

    func testShufflePreviousWrapsAndHandlesEmptyOrder() {
        XCTAssertEqual(PlaybackOrder.previousPosition(before: 0, count: 3), 2)
        XCTAssertEqual(PlaybackOrder.previousPosition(before: 2, count: 3), 1)
        XCTAssertNil(PlaybackOrder.previousPosition(before: 0, count: 0))
    }
}
