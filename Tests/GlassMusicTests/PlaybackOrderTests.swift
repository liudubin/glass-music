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
    }

    func testInvalidRestoredIndexDoesNotLoseQueueEntries() {
        XCTAssertEqual(Set(PlaybackOrder.shuffled(count: 3, currentIndex: 99)), Set(0..<3))
    }
}
