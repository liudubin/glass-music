import XCTest
import Combine
@testable import GlassMusic

final class ReleaseInfoTests: XCTestCase {
    func testChangelogHasCurrentVersionEntry() {
        XCTAssertEqual(ChangelogStore.logs.first?.version, ChangelogStore.currentVersion)
    }

    func testChangelogVersionsAreUnique() {
        let versions = ChangelogStore.logs.map(\.version)
        XCTAssertEqual(versions.count, Set(versions).count)
    }
}

final class TabOrderStoreTests: XCTestCase {
    func testNormalizedFillsMissingTabs() {
        XCTAssertEqual(TabOrderStore.normalized("我的,搜索"), ["我的", "搜索", "主页", "音乐库"])
    }

    func testNormalizedFallsBackToDefaultsWhenEmpty() {
        XCTAssertEqual(TabOrderStore.normalized(""), ["主页", "搜索", "音乐库", "我的"])
        XCTAssertEqual(TabOrderStore.normalized("bad,unknown"), ["主页", "搜索", "音乐库", "我的"])
    }

    func testNormalizedDropsDuplicatesAndInvalid() {
        XCTAssertEqual(TabOrderStore.normalized("invalid,主页,主页"), ["主页", "搜索", "音乐库", "我的"])
    }
}


final class PlaybackClockTests: XCTestCase {
    func testPlaybackClockPublishesProgress() {
        let clock = PlaybackClock()
        let changed = expectation(description: "objectWillChange fired")
        var cancellable: AnyCancellable?
        cancellable = clock.objectWillChange.sink { changed.fulfill() }
        clock.update(progress: 5)
        wait(for: [changed], timeout: 1)
        cancellable?.cancel()
        XCTAssertEqual(clock.progress, 5, accuracy: 0.001)
    }
}
