import SwiftUI

/// 我的 → 音乐收藏
struct ProfileFavoritesSheet: View {
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var player: PlayerManager
    @ObservedObject private var favorites = FavoritesStore.shared
    @ObservedObject private var localLibrary = LocalLibraryStore.shared
    @Environment(\.dismiss) private var dismiss

    private var allSongs: [Song] {
        var seen = Set<String>()
        var songs: [Song] = []
        let localFav = localLibrary.playlists.first(where: { $0.name == "我的收藏歌单" })?.songs ?? []
        let candidates = localFav
            + favorites.neteaseFavoriteSongs
            + favorites.qqFavoriteSongs
            + favorites.kugouFavoriteSongs
            + favorites.pluginFavoriteSongs
        for song in candidates {
            if seen.insert(song.identityKey).inserted {
                songs.append(song)
            }
        }
        return songs
    }

    var body: some View {
        BeansNavigationStack {
            ZStack {
                GlassBackdrop(customColor: theme.backgroundSyncAll ? theme.customBackground : nil)
                if allSongs.isEmpty {
                    EmptyStateView(icon: "heart", text: "还没有收藏歌曲，去点亮红心吧")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(allSongs.enumerated()), id: \.element.identityKey) { index, song in
                                SongCell(song: song, glassRow: true) {
                                    BeansHaptics.tap()
                                    player.play(songs: allSongs, startAt: index)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 4)
                            }
                        }
                        .padding(.top, 8)
                        .padding(.bottom, 40)
                    }
                    .beansScrollIndicatorsHidden()
                }
            }
            .navigationTitle("音乐收藏")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
