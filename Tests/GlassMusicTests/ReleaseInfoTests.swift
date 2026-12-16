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

    func testBuildNumberParsing() {
        XCTAssertEqual(UpdateChecker.buildNumber(fromAssetName: "GlassMusic-61-unsigned.ipa"), 61)
        XCTAssertEqual(UpdateChecker.buildNumber(fromAssetName: "GlassMusic-7-unsigned.ipa"), 7)
        XCTAssertNil(UpdateChecker.buildNumber(fromAssetName: "foo.ipa"))
        XCTAssertNil(UpdateChecker.buildNumber(fromAssetName: "GlassMusic-unsigned.ipa"))
    }

    func testVersionComparison() {
        XCTAssertTrue(UpdateChecker.isNewer("2.1.6", than: "2.1.5"))
        XCTAssertFalse(UpdateChecker.isNewer("2.1.5", than: "2.1.5"))
        XCTAssertFalse(UpdateChecker.isNewer("2.1.4", than: "2.1.5"))
        XCTAssertTrue(UpdateChecker.isNewer("2.2.0", than: "2.1.9"))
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
