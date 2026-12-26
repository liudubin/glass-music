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
        XCTAssertEqual(UpdateChecker.buildNumber(fromAssetName: "GlassMusic-280-v0.1.10-unsigned.ipa"), 280)
        XCTAssertNil(UpdateChecker.buildNumber(fromAssetName: "foo.ipa"))
        XCTAssertNil(UpdateChecker.buildNumber(fromAssetName: "GlassMusic-unsigned.ipa"))
    }

    func testDottedCurrentBuildParsesLeadingComponent() {
        XCTAssertEqual(UpdateChecker.parseBuildNumber("109.1"), 109)
        XCTAssertEqual(UpdateChecker.parseBuildNumber("280"), 280)
        XCTAssertEqual(UpdateChecker.parseBuildNumber(" 12.3.4 "), 12)
        XCTAssertEqual(UpdateChecker.parseBuildNumber(""), 0)
        XCTAssertEqual(UpdateChecker.parseBuildNumber("abc"), 0)
    }

    func testDefaultUpdateServerUsesHTTPS() {
        XCTAssertEqual(UpdateChecker.builtInServerURLString, "https://glassmusic.xin/glassmusic/update.json")
        XCTAssertEqual(UpdateChecker.defaultServerURL?.scheme, "https")
    }

    func testDefaultUpdateServerFallsBackToHTTPIP() {
        XCTAssertEqual(UpdateChecker.fallbackServerURLString, "http://8.163.69.242/glassmusic/update.json")
        XCTAssertEqual(UpdateChecker.defaultServerURLStrings, [
            "https://glassmusic.xin/glassmusic/update.json",
            "http://8.163.69.242/glassmusic/update.json",
        ])
        XCTAssertEqual(UpdateChecker.defaultServerURLs.map(\.absoluteString), UpdateChecker.defaultServerURLStrings)
    }

    func testUpdateAssetNameSanitization() {
        let fallback = "GlassMusic-280-v0.1.10-unsigned.ipa"
        XCTAssertEqual(UpdatePackageStore.safeAssetName("GlassMusic-280-v0.1.10-unsigned.ipa", fallback: fallback), fallback)
        XCTAssertEqual(UpdatePackageStore.safeAssetName("../../Library/evil.ipa", fallback: fallback), "evil.ipa")
        XCTAssertEqual(UpdatePackageStore.safeAssetName("..", fallback: fallback), fallback)
        XCTAssertEqual(UpdatePackageStore.safeAssetName("", fallback: fallback), fallback)
        XCTAssertEqual(UpdatePackageStore.safeAssetName(nil, fallback: fallback), fallback)
    }

    func testCustomServerSimpleJSONParsingFromVersionedAssetName() throws {
        let json: [String: Any] = [
            "version": "0.1.10",
            "ipa_url": "https://glassmusic.xin/glassmusic/GlassMusic-280-v0.1.10-unsigned.ipa"
        ]
        let info = try UpdateChecker.simpleRelease(from: json, fallbackURL: URL(string: "https://glassmusic.xin/glassmusic/update.json")!)
        XCTAssertEqual(info.buildNumber, 280)
        XCTAssertEqual(info.assetName, "GlassMusic-280-v0.1.10-unsigned.ipa")
    }

    func testCustomServerSimpleJSONParsing() throws {
        let json: [String: Any] = [
            "version": "v2.2.0",
            "build": 70,
            "ipa_url": "https://example.com/GlassMusic-70-unsigned.ipa",
            "notes": "hello"
        ]
        let info = try UpdateChecker.simpleRelease(from: json, fallbackURL: URL(string: "https://example.com/update.json")!)
        XCTAssertEqual(info.version, "2.2.0")
        XCTAssertEqual(info.buildNumber, 70)
        XCTAssertEqual(info.assetName, "GlassMusic-70-unsigned.ipa")
        XCTAssertEqual(info.assetURL?.absoluteString, "https://example.com/GlassMusic-70-unsigned.ipa")
        XCTAssertEqual(info.body, "hello")
    }

    func testCustomServerSimpleJSONParsingFromAssetName() throws {
        let json: [String: Any] = [
            "version": "2.2.1",
            "ipa_url": "https://example.com/GlassMusic-71-unsigned.ipa"
        ]
        let info = try UpdateChecker.simpleRelease(from: json, fallbackURL: URL(string: "https://example.com/update.json")!)
        XCTAssertEqual(info.version, "2.2.1")
        XCTAssertEqual(info.buildNumber, 71)
        XCTAssertEqual(info.assetName, "GlassMusic-71-unsigned.ipa")
    }

    func testVersionComparison() {
        XCTAssertTrue(UpdateChecker.isNewer("2.1.6", than: "2.1.5"))
        XCTAssertFalse(UpdateChecker.isNewer("2.1.5", than: "2.1.5"))
        XCTAssertFalse(UpdateChecker.isNewer("2.1.4", than: "2.1.5"))
        XCTAssertTrue(UpdateChecker.isNewer("2.2.0", than: "2.1.9"))
    }
}

final class LiquidGlassPreferenceTests: XCTestCase {
    private let suiteName = "LiquidGlassPreferenceTests"
    private var defaults: UserDefaults { UserDefaults(suiteName: suiteName)! }

    override func setUp() {
        super.setUp()
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testDefaultsToEnabledWhenUnset() {
        // 2.1.5 曾把 Liquid Glass 全局硬关；现在未设置时必须默认开启，否则液态样式看到的仍是磨砂
        XCTAssertTrue(GlassLiquidGlassPreference.isEnabled(in: defaults))
    }

    func testReadsStoredFalse() {
        defaults.set(false, forKey: GlassLiquidGlassPreference.key)
        XCTAssertFalse(GlassLiquidGlassPreference.isEnabled(in: defaults))
    }

    func testReadsStoredTrue() {
        defaults.set(true, forKey: GlassLiquidGlassPreference.key)
        XCTAssertTrue(GlassLiquidGlassPreference.isEnabled(in: defaults))
    }

    func testKeyAndDefaultAreStable() {
        // GlassPane / GlassCard / ProfileView 的 @AppStorage 声明用同一个键与默认值
        XCTAssertEqual(GlassLiquidGlassPreference.key, "glass.liquidGlassEffects")
        XCTAssertTrue(GlassLiquidGlassPreference.defaultValue)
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

final class RotationFrameRateTests: XCTestCase {
    func testAdaptiveLimits() {
        XCTAssertEqual(RotationFrameRate.limit(maximum: 120, highRefresh: true, lowPower: false, thermalState: .nominal), 120)
        XCTAssertEqual(RotationFrameRate.limit(maximum: 60, highRefresh: true, lowPower: false, thermalState: .nominal), 60)
        XCTAssertEqual(RotationFrameRate.limit(maximum: 120, highRefresh: true, lowPower: false, thermalState: .fair), 60)
        XCTAssertEqual(RotationFrameRate.limit(maximum: 120, highRefresh: true, lowPower: true, thermalState: .nominal), 30)
        XCTAssertEqual(RotationFrameRate.limit(maximum: 120, highRefresh: false, lowPower: false, thermalState: .nominal), 30)
    }
}
