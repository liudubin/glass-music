import XCTest
@testable import GlassMusic

final class AccountStoreTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        AccountStore.shared.resetForTesting()
    }

    override func tearDownWithError() throws {
        AccountStore.shared.resetForTesting()
    }

    func testUpsertDeduplicatesByPlatformAndAccountKey() {
        let first = AccountStore.shared.upsert(StoredAccount(
            platform: .netease, nickname: "小明", accountKey: "uid:1", credentials: ["MUSIC_U": "a"]
        ))
        let second = AccountStore.shared.upsert(StoredAccount(
            platform: .netease, nickname: "小明改名了", accountKey: "uid:1", credentials: ["MUSIC_U": "b"]
        ))
        XCTAssertEqual(first.id, second.id, "同一账号键应复用原记录")
        XCTAssertEqual(AccountStore.shared.accounts.count, 1)
        XCTAssertEqual(AccountStore.shared.accounts(for: .netease).first?.nickname, "小明改名了")
        XCTAssertEqual(AccountStore.shared.activeAccount(for: .netease)?.credentials["MUSIC_U"], "b", "新登录的账号成为当前账号")

        AccountStore.shared.upsert(StoredAccount(platform: .qq, nickname: "小红", accountKey: "uin:2", credentials: [:]))
        XCTAssertEqual(AccountStore.shared.accounts.count, 2, "不同平台分别保存")
        XCTAssertEqual(AccountStore.shared.accounts(for: .qq).count, 1)
    }

    func testRemoveClearsActiveMarkerOnlyForRemovedAccount() {
        let a = AccountStore.shared.upsert(StoredAccount(platform: .kugou, nickname: "A", accountKey: "userid:1", credentials: [:]))
        let b = AccountStore.shared.upsert(StoredAccount(platform: .kugou, nickname: "B", accountKey: "userid:2", credentials: [:]))
        XCTAssertEqual(AccountStore.shared.activeAccountID(for: .kugou), b.id)

        AccountStore.shared.remove(a)
        XCTAssertEqual(AccountStore.shared.activeAccountID(for: .kugou), b.id, "移除非当前账号不影响当前标记")

        AccountStore.shared.remove(b)
        XCTAssertNil(AccountStore.shared.activeAccountID(for: .kugou))
        XCTAssertTrue(AccountStore.shared.accounts(for: .kugou).isEmpty)
    }

    func testRestoreAndProfileUpdate() {
        let list = [
            StoredAccount(platform: .qq, nickname: "旧昵称", accountKey: "uin:9", credentials: ["qqmusic_key": "x"]),
        ]
        AccountStore.shared.restore(list)
        XCTAssertEqual(AccountStore.shared.accounts.count, 1)

        AccountStore.shared.updateProfile(platform: .qq, accountKey: "uin:9", nickname: "新昵称", avatarURL: URL(string: "https://example.com/a.png"), vipBadge: "VIP")
        let updated = AccountStore.shared.accounts(for: .qq).first
        XCTAssertEqual(updated?.nickname, "新昵称")
        XCTAssertEqual(updated?.vipBadge, "VIP")
        XCTAssertEqual(updated?.avatarURL?.absoluteString, "https://example.com/a.png")
    }

    func testCodableRoundTripKeepsCredentials() throws {
        let account = StoredAccount(platform: .netease, nickname: "N", accountKey: "uid:7", credentials: ["MUSIC_U": "secret", "__csrf": "c"])
        let data = try JSONEncoder().encode([account])
        let decoded = try JSONDecoder().decode([StoredAccount].self, from: data)
        XCTAssertEqual(decoded.first?.credentials["MUSIC_U"], "secret")
        XCTAssertEqual(decoded.first?.platform, .netease)
    }
}
