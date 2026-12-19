import XCTest
@testable import GlassMusic

final class PlaybackStateStoreTests: XCTestCase {
    private let suite = "PlaybackTests." + UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private let snapshotKey = "beans.player.playbackState.v1"
    private let positionKey = "beans.player.playbackPosition.v1"
    private let songs = [1, 2].map {
        Song(id: $0, name: "Track", artists: "Artist", album: "", coverURL: nil, duration: 180)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testProgressAndTrackChangesLeaveQueueSnapshotUnchanged() throws {
        let store = PlaybackStateStore(defaults: defaults)
        store.save(queue: songs, currentIndex: 0, progress: 0, duration: 180)
        let initial = try XCTUnwrap(defaults.data(forKey: snapshotKey))
        store.save(queue: songs, currentIndex: 1, progress: 24, duration: 183)
        XCTAssertEqual(defaults.data(forKey: snapshotKey), initial)
        let saved = try XCTUnwrap(PlaybackStateStore(defaults: defaults).restore())
        XCTAssertEqual(saved.currentIndex, 1)
        XCTAssertEqual(saved.progress, 24)
        XCTAssertEqual(saved.duration, 183)
    }

    func testReorderedQueueRejectsStalePositionAndCanBeCleared() throws {
        let store = PlaybackStateStore(defaults: defaults)
        store.save(queue: songs, currentIndex: 0, progress: 0, duration: 180)
        store.save(queue: songs, currentIndex: 1, progress: 80, duration: 180)
        let old = try XCTUnwrap(defaults.data(forKey: positionKey))
        store.invalidateQueue()
        store.save(queue: Array(songs.reversed()), currentIndex: 0, progress: 3, duration: 180)
        defaults.set(old, forKey: positionKey)
        let saved = try XCTUnwrap(store.restore())
        XCTAssertEqual(saved.queue.first?.id, 2)
        XCTAssertEqual(saved.currentIndex, 0)
        XCTAssertEqual(saved.progress, 3)
        store.save(queue: [], currentIndex: 0, progress: 0, duration: 0)
        XCTAssertNil(store.restore())
        XCTAssertNil(defaults.data(forKey: positionKey))
    }

    func testLegacySnapshotWithoutID() throws {
        let legacy = PlaybackStateStore.Snapshot(queue: songs, currentIndex: 1, progress: 42,
                                                 duration: 180, savedAt: Date(), id: nil)
        defaults.set(try JSONEncoder().encode(legacy), forKey: snapshotKey)
        let store = PlaybackStateStore(defaults: defaults)
        XCTAssertEqual(store.restore()?.progress, 42)
        store.save(queue: songs, currentIndex: 1, progress: 44, duration: 180)
        XCTAssertNotNil(store.restore()?.id)
    }

    func testLyricBoundariesOffsetsAndBackwardSeek() {
        let lines = [1.0, 3.0, 3.0, 6.0].map { LyricLine(time: $0, text: "Line") }
        XCTAssertNil(LyricTiming.lineIndex(in: [], progress: 5, offset: 0))
        XCTAssertNil(LyricTiming.lineIndex(in: lines, progress: 1, offset: -0.1))
        XCTAssertEqual(LyricTiming.lineIndex(in: lines, progress: 2, offset: 1), 2)
        XCTAssertEqual(LyricTiming.lineIndex(in: lines, progress: 30, offset: 0), 3)
        XCTAssertEqual(LyricTiming.lineIndex(in: lines, progress: 1, offset: 0), 0)
    }
}
