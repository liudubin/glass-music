import XCTest
@testable import GlassMusic

final class CachePersistenceTests: XCTestCase {
    private let suite = "CachePersistenceTests." + UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func song(_ id: Int) -> Song {
        Song(id: id, name: "Track \(id)", artists: "Artist", album: "", coverURL: nil, duration: 180)
    }

    func testDetailConcurrentSavesPersistAllEntriesAndClearRemovesThem() {
        let cache = DetailSongsCache(defaults: defaults)
        DispatchQueue.concurrentPerform(iterations: 64) { index in
            cache.save([song(index)], for: "entry-\(index)")
        }
        for index in 0..<64 {
            XCTAssertEqual(cache.cachedSongs(for: "entry-\(index)")?.songs, [song(index)])
        }

        let key = "glass.detailSongsCache.v1"
        let predicate = NSPredicate { [self] _, _ in
            guard let data = defaults.data(forKey: key),
                  let entries = try? JSONDecoder().decode([String: DetailSongsCache.Entry].self, from: data) else { return false }
            return entries.count == 64
        }
        wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: nil)], timeout: 5)
        cache.clear()
        XCTAssertEqual(cache.storageSize(), 0)
        XCTAssertNil(DetailSongsCache(defaults: defaults).cachedSongs(for: "entry-0"))
    }

    func testSyncedCacheClearKeepsOtherAccountsAfterConcurrentSaves() {
        let cache = SyncedPlaylistCache(defaults: defaults)
        let playlists = (0..<32).map { Playlist(id: $0, name: "List \($0)", coverURL: nil) }
        cache.savePlaylists(playlists, source: .netease, accountID: "A")
        cache.savePlaylists(playlists, source: .netease, accountID: "B")
        DispatchQueue.concurrentPerform(iterations: playlists.count) { index in
            cache.saveSongs([song(index)], playlist: playlists[index], accountID: "A")
            cache.saveSongs([song(index)], playlist: playlists[index], accountID: "B")
        }
        cache.clear(source: .netease, accountID: "A")
        // 持久化最终快照后重新读取，而不是只判断内存缓存。
        let key = "glass.syncedPlaylistCache.songs.v1"
        let predicate = NSPredicate { [self] _, _ in
            guard let data = defaults.data(forKey: key),
                  let entries = try? JSONDecoder().decode([String: SyncedPlaylistCache.SongEntry].self, from: data) else { return false }
            return entries.count == playlists.count && entries.keys.allSatisfy { $0.hasPrefix("netease|B|") }
        }
        wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: nil)], timeout: 5)
        let restored = SyncedPlaylistCache(defaults: defaults)
        XCTAssertNil(restored.cachedPlaylists(source: .netease, accountID: "A"))
        XCTAssertEqual(restored.cachedPlaylists(source: .netease, accountID: "B")?.playlists, playlists)
        for (index, playlist) in playlists.enumerated() {
            XCTAssertNil(restored.cachedSongs(playlist: playlist, accountID: "A"))
            XCTAssertEqual(restored.cachedSongs(playlist: playlist, accountID: "B")?.songs, [song(index)])
        }
    }
}
