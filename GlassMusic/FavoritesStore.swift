import Foundation

/// 收藏管理（红心）：网易云登录后同步到网易云云端；QQ 本地持久化，
/// 登录 QQ 时尽力同步到 QQ 云端（music.srfDissong），失败不影响本地收藏。
final class FavoritesStore: ObservableObject {
    static let shared = FavoritesStore()

    /// QQ 红心收藏（本地持久化，供音乐库展示）
    @Published private(set) var qqFavoriteSongs: [Song] = []
    /// 网易云红心收藏（本地缓存 + 云端同步）
    @Published private(set) var neteaseFavoriteSongs: [Song] = []
    /// 酷狗红心收藏（本地持久化，酷狗暂无稳定云端红心写入接口）
    @Published private(set) var kugouFavoriteSongs: [Song] = []
    /// 第三方插件歌曲收藏（仅本地）
    @Published private(set) var pluginFavoriteSongs: [Song] = []

    private let defaults = UserDefaults.standard
    private let neteaseKey = "glass.fav.netease.v1"
    private let qqKey = "glass.fav.qq.v1"
    private let qqAccountKey = "glass.fav.qq.account.v1"
    private let kugouKey = "glass.fav.kugou.v1"
    private let pluginKey = "glass.fav.plugin.v1"
    /// 当前 qqFavoriteSongs 所属的 QQ 账号标识，用于切换账号时丢弃旧账号红心
    private var qqFavoritesAccountID: String

    private init() {
        qqFavoritesAccountID = UserDefaults.standard.string(forKey: "glass.fav.qq.account.v1") ?? ""
        qqFavoriteSongs = Self.loadSongs(qqKey)
        neteaseFavoriteSongs = Self.loadSongs(neteaseKey)
        kugouFavoriteSongs = Self.loadSongs(kugouKey)
        pluginFavoriteSongs = Self.loadSongs(pluginKey)
    }

    private var currentQQAccountID: String {
        let auth = QQMusicAuth.shared
        let normalized = auth.uin
        if !normalized.isEmpty, normalized != "0" { return normalized }
        let raw = auth.rawUin
        return raw.isEmpty ? auth.playlistUin : raw
    }

    /// 该歌曲是否已收藏
    func isLiked(_ song: Song?) -> Bool {
        guard let song else { return false }
        switch song.source {
        case .netease:
            return neteaseFavoriteSongs.contains { $0.id == song.id }
        case .qq:
            if let mid = song.qqMid, !mid.isEmpty {
                return qqFavoriteSongs.contains { $0.qqMid == mid || $0.identityKey == song.identityKey }
            }
            return qqFavoriteSongs.contains { $0.identityKey == song.identityKey }
        case .kugou:
            return kugouFavoriteSongs.contains { $0.identityKey == song.identityKey }
        case .plugin:
            return pluginFavoriteSongs.contains { $0.identityKey == song.identityKey }
        }
    }

    /// 切换收藏状态；返回是否成功（云端同步失败时网易云会回滚）
    @discardableResult
    func toggle(_ song: Song) async -> Bool {
        switch song.source {
        case .netease:
            let liked = !isLiked(song)
            updateNetease(song, liked: liked)
            do {
                let ok = try await NetEaseAPI.shared.like(id: song.id, liked: liked)
                if !ok {
                    updateNetease(song, liked: !liked)
                    return false
                }
                return true
            } catch {
                updateNetease(song, liked: !liked)
                return false
            }
        case .qq:
            let liked = !isLiked(song)
            updateQQ(song, liked: liked)
            guard let mid = song.qqMid, !mid.isEmpty else {
                GlassLogger.shared.log("QQ 红心缺少 songmid，已保留本地收藏：\(song.name) liked=\(liked)", level: .warn)
                return true
            }
            if QQMusicAuth.shared.isLoggedIn {
                let ok = (try? await QQMusicAPI.shared.like(songmid: mid, liked: liked)) ?? false
                if !ok {
                    GlassLogger.shared.log("QQ 红心云端同步失败，已保留本地收藏：\(song.name) liked=\(liked)", level: .warn)
                }
            }
            return true
        case .kugou:
            let liked = !isLiked(song)
            updateKugou(song, liked: liked)
            return true
        case .plugin:
            updatePlugin(song, liked: !isLiked(song))
            return true
        }
    }

    /// 移除 QQ 收藏（音乐库侧滑删除）
    func removeQQFavorite(_ song: Song) {
        updateQQ(song, liked: false)
    }

    /// 登录 QQ / 微信后从 QQ 音乐云端同步“我的喜欢”。
    /// 切换到不同 QQ 账号时先清空旧账号收藏；同一账号的空响应仍视为接口异常，避免误清空本地。
    @MainActor
    func syncQQFromCloud() async {
        guard QQMusicAuth.shared.isLoggedIn else { return }
        let accountID = currentQQAccountID
        guard !accountID.isEmpty else { return }
        let accountChanged = !qqFavoritesAccountID.isEmpty && qqFavoritesAccountID != accountID
        if accountChanged {
            qqFavoriteSongs = []
            saveSongs(qqFavoriteSongs, key: qqKey)
        }
        qqFavoritesAccountID = accountID
        defaults.set(accountID, forKey: qqAccountKey)
        guard let songs = try? await QQMusicAPI.shared.favoriteSongs() else { return }
        guard currentQQAccountID == accountID else { return }
        if songs.isEmpty {
            if accountChanged {
                qqFavoriteSongs = []
                saveSongs(qqFavoriteSongs, key: qqKey)
            }
            return
        }
        qqFavoriteSongs = songs
        saveSongs(qqFavoriteSongs, key: qqKey)
    }

    private func updateNetease(_ song: Song, liked: Bool) {
        if liked {
            neteaseFavoriteSongs.removeAll { $0.id == song.id }
            neteaseFavoriteSongs.insert(song, at: 0)
        } else {
            neteaseFavoriteSongs.removeAll { $0.id == song.id }
        }
        saveSongs(neteaseFavoriteSongs, key: neteaseKey)
    }

    private func updateQQ(_ song: Song, liked: Bool) {
        if liked {
            qqFavoriteSongs.removeAll { existing in
                existing.identityKey == song.identityKey
                    || (existing.qqMid != nil && song.qqMid != nil && existing.qqMid == song.qqMid)
            }
            qqFavoriteSongs.insert(song, at: 0)
        } else {
            qqFavoriteSongs.removeAll { existing in
                existing.identityKey == song.identityKey
                    || (existing.qqMid != nil && song.qqMid != nil && existing.qqMid == song.qqMid)
            }
        }
        saveSongs(qqFavoriteSongs, key: qqKey)
        let accountID = currentQQAccountID
        if !accountID.isEmpty, accountID != "0" {
            qqFavoritesAccountID = accountID
            defaults.set(accountID, forKey: qqAccountKey)
        }
    }

    private func updateKugou(_ song: Song, liked: Bool) {
        if liked {
            kugouFavoriteSongs.removeAll { $0.identityKey == song.identityKey }
            kugouFavoriteSongs.insert(song, at: 0)
        } else {
            kugouFavoriteSongs.removeAll { $0.identityKey == song.identityKey }
        }
        saveSongs(kugouFavoriteSongs, key: kugouKey)
    }

    private func updatePlugin(_ song: Song, liked: Bool) {
        if liked {
            pluginFavoriteSongs.removeAll { $0.identityKey == song.identityKey }
            pluginFavoriteSongs.insert(song, at: 0)
        } else {
            pluginFavoriteSongs.removeAll { $0.identityKey == song.identityKey }
        }
        saveSongs(pluginFavoriteSongs, key: pluginKey)
    }

    private static func loadSongs(_ key: String) -> [Song] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([Song].self, from: data) else { return [] }
        return saved
    }

    private func saveSongs(_ songs: [Song], key: String) {
        if let data = try? JSONEncoder().encode(songs) {
            defaults.set(data, forKey: key)
        }
    }

    /// 退出网易云登录 / 切换账号时清空本地网易云收藏缓存（保留其它平台收藏）
    func resetNetease() {
        neteaseFavoriteSongs = []
        defaults.removeObject(forKey: neteaseKey)
    }

    /// 退出 QQ 登录 / 切换 QQ 账号时清空本地 QQ 收藏缓存
    func resetQQ() {
        qqFavoriteSongs = []
        qqFavoritesAccountID = ""
        defaults.removeObject(forKey: qqKey)
        defaults.removeObject(forKey: qqAccountKey)
    }

    /// 退出酷狗登录 / 切换酷狗账号时清空本地酷狗收藏缓存
    func resetKugou() {
        kugouFavoriteSongs = []
        defaults.removeObject(forKey: kugouKey)
    }
}
