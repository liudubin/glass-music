import XCTest
@testable import GlassMusic

final class AnimationClockTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 100)

    func testPauseAndResumeExcludeInactiveTime() {
        var clock = AnimationClock()
        clock.setRunning(true, at: start)
        clock.setRunning(false, at: start.addingTimeInterval(2))
        XCTAssertEqual(clock.elapsed(at: start.addingTimeInterval(100)), 2, accuracy: 0.001)
        clock.setRunning(true, at: start.addingTimeInterval(100))
        XCTAssertEqual(clock.elapsed(at: start.addingTimeInterval(101)), 3, accuracy: 0.001)
    }

    func testRepeatedLifecycleUpdatesDoNotResetTime() {
        var clock = AnimationClock()
        clock.setRunning(true, at: start)
        clock.setRunning(true, at: start.addingTimeInterval(2))
        clock.setRunning(false, at: start.addingTimeInterval(3))
        clock.setRunning(false, at: start.addingTimeInterval(4))
        XCTAssertEqual(clock.elapsed(at: start.addingTimeInterval(10)), 3, accuracy: 0.001)
    }

    func testInactiveClockAndEarlierTimelineDateStayAtZero() {
        var clock = AnimationClock()
        XCTAssertEqual(clock.elapsed(at: start), 0)
        clock.setRunning(true, at: start)
        XCTAssertEqual(clock.elapsed(at: start.addingTimeInterval(-1)), 0)
    }
}
