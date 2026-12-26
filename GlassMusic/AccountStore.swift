import Foundation
import SwiftUI

/// 已保存的平台账号：同一平台可同时保存多个账号并一键切换。
///
/// 凭据（Cookie / token）只保存在本机 UserDefaults（与各平台原有的存储方式一致，重签后 Bundle ID 变化也不受影响），
/// 随「备份与恢复」一起导出（用户选择包含账号时）。
struct StoredAccount: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var platform: SearchProvider
    var nickname: String
    var avatarURL: URL?
    var vipBadge: String?
    /// 平台内唯一键（uid / uin / userid），拿不到时退回昵称
    var accountKey: String
    var credentials: [String: String]
    var addedAt: Date = Date()

    var isActive: Bool {
        AccountStore.shared.activeAccountID(for: platform) == id
    }

    private enum CodingKeys: String, CodingKey { case id, platform, nickname, avatarURL, vipBadge, accountKey, credentials, addedAt }

    init(id: UUID = UUID(), platform: SearchProvider, nickname: String, avatarURL: URL? = nil, vipBadge: String? = nil, accountKey: String, credentials: [String: String], addedAt: Date = Date()) {
        self.id = id
        self.platform = platform
        self.nickname = nickname
        self.avatarURL = avatarURL
        self.vipBadge = vipBadge
        self.accountKey = accountKey
        self.credentials = credentials
        self.addedAt = addedAt
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(platform.rawValue, forKey: .platform)
        try c.encode(nickname, forKey: .nickname)
        try c.encodeIfPresent(avatarURL, forKey: .avatarURL)
        try c.encodeIfPresent(vipBadge, forKey: .vipBadge)
        try c.encode(accountKey, forKey: .accountKey)
        try c.encode(credentials, forKey: .credentials)
        try c.encode(addedAt, forKey: .addedAt)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        let rawPlatform = try c.decodeIfPresent(String.self, forKey: .platform) ?? SearchProvider.netease.rawValue
        platform = SearchProvider(rawValue: rawPlatform) ?? .netease
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname) ?? ""
        avatarURL = try c.decodeIfPresent(URL.self, forKey: .avatarURL)
        vipBadge = try c.decodeIfPresent(String.self, forKey: .vipBadge)
        accountKey = try c.decodeIfPresent(String.self, forKey: .accountKey) ?? nickname
        credentials = try c.decodeIfPresent([String: String].self, forKey: .credentials) ?? [:]
        addedAt = try c.decodeIfPresent(Date.self, forKey: .addedAt) ?? Date()
    }
}

final class AccountStore: ObservableObject {
    static let shared = AccountStore()

    private let storageKey = "glass.accounts.v1"
    private let activeKeyPrefix = "glass.accounts.active."
    private let defaults = UserDefaults.standard

    @Published private(set) var accounts: [StoredAccount] = []

    private init() {
        if let data = defaults.data(forKey: storageKey),
           let list = try? JSONDecoder().decode([StoredAccount].self, from: data) {
            accounts = list
        }
    }

    // MARK: - 查询

    func accounts(for platform: SearchProvider) -> [StoredAccount] {
        accounts.filter { $0.platform == platform }
    }

    func activeAccountID(for platform: SearchProvider) -> UUID? {
        guard let raw = defaults.string(forKey: activeKeyPrefix + platform.rawValue) else { return nil }
        return accounts.contains { $0.id.uuidString == raw } ? UUID(uuidString: raw) : nil
    }

    func activeAccount(for platform: SearchProvider) -> StoredAccount? {
        guard let id = activeAccountID(for: platform) else { return nil }
        return accounts.first { $0.id == id }
    }

    func isSaved(_ account: StoredAccount) -> Bool {
        accounts.contains { $0.id == account.id }
    }

    // MARK: - 增删改

    @discardableResult
    func upsert(_ account: StoredAccount) -> StoredAccount {
        var copy = account
        perform {
            var list = self.accounts
            if let index = list.firstIndex(where: { $0.platform == account.platform && $0.accountKey == account.accountKey }) {
                copy.id = list[index].id
                copy.addedAt = list[index].addedAt
                list[index] = copy
            } else {
                list.append(copy)
            }
            self.accounts = list
            self.defaults.set(copy.id.uuidString, forKey: self.activeKeyPrefix + copy.platform.rawValue)
        }
        return copy
    }

    func remove(_ account: StoredAccount) {
        perform {
            let wasActive = self.activeAccountID(for: account.platform) == account.id
            self.accounts.removeAll { $0.id == account.id }
            if wasActive {
                self.defaults.removeObject(forKey: self.activeKeyPrefix + account.platform.rawValue)
                switch account.platform {
                case .netease: FavoritesStore.shared.resetNetease()
                case .qq: FavoritesStore.shared.resetQQ()
                case .kugou: FavoritesStore.shared.resetKugou()
                }
            }
        }
    }

    func updateProfile(platform: SearchProvider, accountKey: String?, nickname: String, avatarURL: URL?, vipBadge: String?) {
        perform {
            let targetIndex: Int?
            if let accountKey = accountKey {
                targetIndex = self.accounts.firstIndex {
                    $0.platform == platform && $0.accountKey == accountKey
                }
            } else if let activeID = self.activeAccountID(for: platform) {
                targetIndex = self.accounts.firstIndex {
                    $0.platform == platform && $0.id == activeID
                }
            } else {
                targetIndex = nil
            }
            guard let index = targetIndex else { return }
            self.accounts[index].nickname = nickname
            self.accounts[index].avatarURL = avatarURL ?? self.accounts[index].avatarURL
            self.accounts[index].vipBadge = vipBadge ?? self.accounts[index].vipBadge
        }
    }

    /// 从备份恢复
    func restore(_ list: [StoredAccount]) {
        perform { self.accounts = list }
    }

    // MARK: - 登录成功后的采集

    func captureNetEase(user: NetEaseUser) {
        let accountKey = "uid:\(user.uid)"
        if let active = activeAccount(for: .netease), active.accountKey != accountKey {
            FavoritesStore.shared.resetNetease()
        }
        upsert(StoredAccount(
            platform: .netease,
            nickname: user.nickname,
            avatarURL: user.avatarURL,
            vipBadge: user.vipBadge,
            accountKey: accountKey,
            credentials: NetEaseAPI.shared.currentCookies()
        ))
    }

    /// QQ 账号在 AccountStore 中的唯一键（与 captureQQ / fetchProfile 的写入保持一致）。
    static func qqAccountKey(uin: String, credentials: [String: String], nickname: String) -> String {
        let key = uin.isEmpty || uin == "0"
            ? (credentials["uin"] ?? credentials["wxuin"] ?? nickname)
            : uin
        return "uin:\(key)"
    }

    func captureQQ(credentials: [String: String], nickname: String) {
        let uin = QQMusicAuth.shared.uin
        let accountKey = Self.qqAccountKey(uin: uin, credentials: credentials, nickname: nickname)
        if let active = activeAccount(for: .qq), active.accountKey != accountKey {
            FavoritesStore.shared.resetQQ()
        }
        upsert(StoredAccount(
            platform: .qq,
            nickname: nickname,
            avatarURL: nil,
            vipBadge: QQMusicAuth.shared.vipBadge,
            accountKey: accountKey,
            credentials: credentials
        ))
    }

    func captureKugou(credentials: [String: String], nickname: String, avatar: String, vipType: Int) {
        let userID = (credentials["userid"] ?? credentials["user_id"] ?? "").filter(\.isNumber)
        let accountKey = "userid:\(userID.isEmpty ? nickname : userID)"
        if let active = activeAccount(for: .kugou), active.accountKey != accountKey {
            FavoritesStore.shared.resetKugou()
        }
        upsert(StoredAccount(
            platform: .kugou,
            nickname: nickname,
            avatarURL: URL(string: avatar),
            vipBadge: vipType > 0 ? "VIP" : nil,
            accountKey: accountKey,
            credentials: credentials
        ))
    }

    // MARK: - 切换

    /// 把已保存账号的凭据写回对应平台单例并刷新资料；成功后标记为当前账号。
    @MainActor
    func switchTo(_ account: StoredAccount, auth: AuthStore) async throws {
        let switchedAccount = activeAccount(for: account.platform)?.id != account.id
        if switchedAccount {
            switch account.platform {
            case .netease: FavoritesStore.shared.resetNetease()
            case .qq: FavoritesStore.shared.resetQQ()
            case .kugou: FavoritesStore.shared.resetKugou()
            }
        }
        switch account.platform {
        case .netease:
            NetEaseAPI.shared.clearCookies()
            NetEaseAPI.shared.importWebCookies(account.credentials)
            try await auth.finishLogin()
        case .qq:
            QQMusicAuth.shared.importCookies(account.credentials, nickname: account.nickname)
            await QQMusicAuth.shared.fetchProfile()
            await QQMusicAuth.shared.fetchVIPStatus()
            await FavoritesStore.shared.syncQQFromCloud()
        case .kugou:
            KugouMusicAuth.shared.restore(account.credentials)
        }
        defaults.set(account.id.uuidString, forKey: activeKeyPrefix + account.platform.rawValue)
    }

    // MARK: - 持久化（主线程）

    #if DEBUG
    /// 单元测试用：清空已保存账号与当前账号标记
    func resetForTesting() {
        perform {
            self.accounts = []
            self.defaults.removeObject(forKey: self.storageKey)
            for provider in SearchProvider.allCases {
                self.defaults.removeObject(forKey: self.activeKeyPrefix + provider.rawValue)
            }
        }
    }
    #endif

    private func perform(_ update: () -> Void) {
        if Thread.isMainThread {
            update()
            persist()
        } else {
            DispatchQueue.main.sync {
                update()
                self.persist()
            }
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(accounts) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
