import Combine
import XCTest
@testable import GlassMusic

final class LocalLibraryStoreTests: XCTestCase {
    private let suite = "LocalLibraryTests." + UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func song(_ id: Int, source: SongSource = .netease) -> Song {
        Song(id: id, name: "Track \(id)", artists: "Artist", album: "", coverURL: nil,
             duration: 180, source: source)
    }

    func testBatchAddDeduplicatesByIdentityAndPublishesOnce() {
        let store = LocalLibraryStore(defaults: defaults)
        let playlist = store.createPlaylist(name: "Batch")
        store.addSong(song(1), to: playlist.id)
        var publications = 0
        let subscription = store.$playlists.dropFirst().sink { _ in publications += 1 }
        defer { subscription.cancel() }

        let expected = [song(1), song(2), song(1, source: .qq)]
        XCTAssertEqual(store.addSongs([song(1), song(2), song(2), song(1, source: .qq)], to: playlist.id), 2)
        XCTAssertEqual(store.playlists.first?.songs, expected)
        XCTAssertEqual(publications, 1)
        XCTAssertEqual(store.addSongs(expected, to: playlist.id), 0)
        XCTAssertEqual(store.addSongs(expected, to: UUID()), 0)
        XCTAssertEqual(publications, 1)
        XCTAssertEqual(LocalLibraryStore(defaults: defaults).playlists.first?.songs, expected)
    }

    func testSyncCreatesAndUpdatesPlaylistWithOnePublicationPerChange() {
        let store = LocalLibraryStore(defaults: defaults)
        var publications = 0
        let subscription = store.$playlists.dropFirst().sink { _ in publications += 1 }
        defer { subscription.cancel() }

        XCTAssertEqual(store.syncSongs([song(3), song(3), song(4)], intoPlaylistNamed: "Synced"), 2)
        XCTAssertEqual(publications, 1)
        XCTAssertEqual(store.syncSongs([song(4), song(5)], intoPlaylistNamed: "Synced"), 1)
        XCTAssertEqual(publications, 2)
        XCTAssertEqual(store.syncSongs([], intoPlaylistNamed: "Empty"), 0)
        XCTAssertEqual(publications, 3)
        XCTAssertEqual(store.playlists.map(\.name), ["Synced", "Empty"])
        XCTAssertEqual(store.playlists.first?.songs, [song(3), song(4), song(5)])
        XCTAssertEqual(LocalLibraryStore(defaults: defaults).playlists, store.playlists)
    }

    func testRemoveFromAllPlaylistsPublishesOnceAndPreservesOtherSources() {
        let store = LocalLibraryStore(defaults: defaults)
        _ = store.syncSongs([song(1), song(1, source: .qq)], intoPlaylistNamed: "First")
        _ = store.syncSongs([song(2), song(1)], intoPlaylistNamed: "Second")
        _ = store.syncSongs([song(3)], intoPlaylistNamed: "Third")
        var publications = 0
        let subscription = store.$playlists.dropFirst().sink { _ in publications += 1 }
        defer { subscription.cancel() }

        XCTAssertEqual(store.removeSongFromAllPlaylists(song(1)), 2)
        XCTAssertEqual(publications, 1)
        XCTAssertEqual(store.playlists.map(\.songs), [[song(1, source: .qq)], [song(2)], [song(3)]])
        XCTAssertEqual(store.removeSongFromAllPlaylists(song(1)), 0)
        XCTAssertEqual(publications, 1)
        XCTAssertEqual(LocalLibraryStore(defaults: defaults).playlists, store.playlists)
    }
}
