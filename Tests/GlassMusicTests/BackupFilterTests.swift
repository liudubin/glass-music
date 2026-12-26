import XCTest
@testable import GlassMusic

final class BackupFilterTests: XCTestCase {
    func testAccountAndSecretKeysExcludedWhenAccountsOmitted() {
        XCTAssertTrue(SettingsView.isExcludedBackupKey("glass.accounts.v1", includeAccounts: false))
        XCTAssertTrue(SettingsView.isExcludedBackupKey("glass.accounts.active.netease", includeAccounts: false))
        XCTAssertTrue(SettingsView.isExcludedBackupKey("glass.accounts.active.qq", includeAccounts: false))
        XCTAssertTrue(SettingsView.isExcludedBackupKey("glass.unblock.presets", includeAccounts: false))
        XCTAssertTrue(SettingsView.isExcludedBackupKey("glass.netease.cookies", includeAccounts: false))
        XCTAssertTrue(SettingsView.isExcludedBackupKey("glass.user", includeAccounts: false))
    }

    func testAccountKeysIncludedWhenAccountsRequested() {
        XCTAssertFalse(SettingsView.isExcludedBackupKey("glass.accounts.v1", includeAccounts: true))
        XCTAssertFalse(SettingsView.isExcludedBackupKey("glass.accounts.active.netease", includeAccounts: true))
        XCTAssertFalse(SettingsView.isExcludedBackupKey("glass.unblock.presets", includeAccounts: true))
    }

    func testNormalSettingsStillIncluded() {
        XCTAssertFalse(SettingsView.isExcludedBackupKey("glass.themeMode", includeAccounts: false, includeWallpapers: true))
    }
}
