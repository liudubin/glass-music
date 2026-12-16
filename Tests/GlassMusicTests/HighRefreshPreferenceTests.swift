import XCTest
@testable import GlassMusic

final class HighRefreshPreferenceTests: XCTestCase {
    func testLaunchPreservesDisabledPreference() throws {
        let suite = "HighRefreshTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: HighRefreshKeeper.defaultsKey)
        HighRefreshKeeper.registerDefaults(defaults: defaults)
        XCTAssertFalse(defaults.bool(forKey: HighRefreshKeeper.defaultsKey))
    }

    func testNewInstallEnablesHighRefreshByDefault() throws {
        let suite = "HighRefreshTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        HighRefreshKeeper.registerDefaults(defaults: defaults)
        XCTAssertTrue(defaults.bool(forKey: HighRefreshKeeper.defaultsKey))
    }
}
