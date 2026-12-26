import XCTest
@testable import GlassMusic

final class BackupFilterTests: XCTestCase {
    func testAccountAndSecretKeysExcludedWhenAccountsOmitted() {
        XCTAssertTrue(ProfileView.isExcludedBackupKey("glass.accounts.v1", includeAccounts: false))
        XCTAssertTrue(ProfileView.isExcludedBackupKey("glass.accounts.active.netease", includeAccounts: false))
        XCTAssertTrue(ProfileView.isExcludedBackupKey("glass.accounts.active.qq", includeAccounts: false))
        XCTAssertTrue(ProfileView.isExcludedBackupKey("glass.unblock.presets", includeAccounts: false))
        XCTAssertTrue(ProfileView.isExcludedBackupKey("glass.netease.cookies", includeAccounts: false))
        XCTAssertTrue(ProfileView.isExcludedBackupKey("glass.user", includeAccounts: false))
    }

    func testAccountKeysIncludedWhenAccountsRequested() {
        XCTAssertFalse(ProfileView.isExcludedBackupKey("glass.accounts.v1", includeAccounts: true))
        XCTAssertFalse(ProfileView.isExcludedBackupKey("glass.accounts.active.netease", includeAccounts: true))
        XCTAssertFalse(ProfileView.isExcludedBackupKey("glass.unblock.presets", includeAccounts: true))
    }

    func testNormalSettingsStillIncluded() {
        XCTAssertFalse(ProfileView.isExcludedBackupKey("glass.themeMode", includeAccounts: false, includeWallpapers: true))
    }
}
