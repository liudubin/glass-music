import XCTest
@testable import GlassMusic

final class FavoritesStoreTests: XCTestCase {
    override func tearDown() {
        FavoritesStore.shared.resetNetease()
        FavoritesStore.shared.resetQQ()
        FavoritesStore.shared.resetKugou()
        super.tearDown()
    }

    func testResetKugouClearsFavoriteCache() async {
        let song = Song(
            id: 9001,
            name: "测试歌曲",
            artists: "测试歌手",
            album: "测试专辑",
            coverURL: nil,
            duration: 100,
            source: .kugou,
            kugouHash: "hash-9001"
        )
        _ = await FavoritesStore.shared.toggle(song)
        XCTAssertTrue(FavoritesStore.shared.isLiked(song))
        FavoritesStore.shared.resetKugou()
        XCTAssertFalse(FavoritesStore.shared.isLiked(song))
        XCTAssertTrue(FavoritesStore.shared.kugouFavoriteSongs.isEmpty)
    }

    func testResetQQAndNeteaseClearPublishedLists() {
        FavoritesStore.shared.resetQQ()
        XCTAssertTrue(FavoritesStore.shared.qqFavoriteSongs.isEmpty)
        FavoritesStore.shared.resetNetease()
        XCTAssertTrue(FavoritesStore.shared.neteaseFavoriteSongs.isEmpty)
    }
}
