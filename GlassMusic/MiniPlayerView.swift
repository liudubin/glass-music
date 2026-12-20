import SwiftUI

struct MiniPlayerView: View {
    enum Presentation {
        case dock
        case accessory

        var showsCardSurface: Bool { self == .dock }
    }

    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var player: PlayerManager
    @State private var activeLine: Int?
    @Binding var showPlayer: Bool
    var presentation: Presentation = .dock
    var transitionNamespace: Namespace.ID?
    @State private var miniLyrics: [LyricLine] = []
    @AppStorage("glass.lyricOffset") private var lyricOffset = 0.0
    @AppStorage("glass.uiStyle") private var uiStyleRaw = GlassUIStyle.liquid.rawValue
    @AppStorage("glass.showSongVIPBadge") private var showSongVIPBadge = true

    private var coverSize: CGFloat { presentation == .accessory ? 34 : 36 }
    private var controlSize: CGFloat { presentation == .accessory ? 26 : 32 }
    private var containerRadius: CGFloat { 18 }
    private var verticalPadding: CGFloat { 4 }

    private var currentLyricLine: LyricLine? {
        guard let activeLine, miniLyrics.indices.contains(activeLine) else { return nil }
        return miniLyrics[activeLine]
    }

    var body: some View {
        let _ = theme.accent
        HStack(spacing: presentation == .accessory ? 6 : 12) {
            ZStack {
                Circle()
                    .fill(theme.accent.highlight.opacity(0.32))
                    .frame(width: 42, height: 42)
                    .blur(radius: 9)
                CoverImage(url: player.currentSong?.coverURL, size: coverSize, cornerRadius: 7)
            }
            .frame(width: presentation == .accessory ? 38 : 42, height: presentation == .accessory ? 38 : 42)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(player.currentSong?.name ?? "")
                        .font(GlassFont.appFont(12, .semibold))
                        .foregroundStyle(Color.glassLabel)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    if showSongVIPBadge, player.currentSong?.isVIP == true {
                        Text("VIP")
                            .font(GlassFont.appFont(8, .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color(red: 0.93, green: 0.25, blue: 0.22)))
                            .fixedSize()
                            .layoutPriority(1)
                    }
                }
                Text(currentLyricLine?.text ?? player.currentSong?.artists ?? "")
                    .font(GlassFont.appFont(10))
                    .foregroundStyle(Color.glassComment)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.82)
                    .animation(.easeInOut(duration: 0.25), value: currentLyricLine?.text)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .layoutPriority(2)
            Spacer(minLength: 8)
            Button {
                GlassHaptics.tap()
                player.previous()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: presentation == .accessory ? 11 : 13, weight: .semibold))
                    .foregroundStyle(Color.glassLabel)
                    .frame(width: controlSize, height: controlSize)
                    .contentShape(Circle())
            }
            .buttonStyle(GlassPressButtonStyle())
            Button {
                GlassHaptics.tap()
                player.togglePlayPause()
            } label: {
                PlayPauseMorphIcon(isPlaying: player.isPlaying, size: presentation == .accessory ? 14 : 16)
                    .foregroundStyle(Color.glassLabel)
                    .frame(width: controlSize, height: controlSize)
                    .contentShape(Circle())
            }
            .buttonStyle(GlassPressButtonStyle())
            Button {
                GlassHaptics.tap()
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: presentation == .accessory ? 11 : 13, weight: .semibold))
                    .foregroundStyle(Color.glassLabel)
                    .frame(width: controlSize, height: controlSize)
                    .contentShape(Circle())
            }
            .buttonStyle(GlassPressButtonStyle())
        }
        .padding(.leading, presentation == .accessory ? 8 : 10)
        .padding(.trailing, presentation == .accessory ? 4 : 6)
        .padding(.vertical, verticalPadding)
        .background {
            LyricClockObserver(lines: miniLyrics, offset: lyricOffset, index: $activeLine)
        }
        .background {
            if presentation.showsCardSurface {
                // 普通底部浮层：保留卡片质感与阴影。
                GlassPane(
                    shape: RoundedRectangle(cornerRadius: containerRadius, style: .continuous),
                    forceLiquid: false
                )
                .overlay {
                    LinearGradient(
                        colors: [.white.opacity(0.25), .clear, .white.opacity(0.05)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                }
                .overlay {
                    RoundedRectangle(cornerRadius: containerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.45), .white.opacity(0.08)],
                                startPoint: .top, endPoint: .bottom
                            ),
                            lineWidth: 0.8
                        )
                }
            } else {
                // 进入底栏 accessory 时不再叠一层卡片，交给系统/底栏容器去承载。
                RoundedRectangle(cornerRadius: containerRadius, style: .continuous)
                    .fill(.clear)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: containerRadius, style: .continuous))
        .shadow(color: presentation.showsCardSurface ? .black.opacity(0.16) : .clear, radius: 12, y: 6)
        .scaleEffect(showPlayer ? 0.985 : 1)
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: showPlayer)
        .contentShape(RoundedRectangle(cornerRadius: containerRadius, style: .continuous))
        .onTapGesture {
            GlassHaptics.tap()
            showPlayer = true
        }
        .transitionSource(in: transitionNamespace)
        .padding(.horizontal, presentation.showsCardSurface ? 12 : 0)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("mini-player")
        .task(id: player.currentSong?.identityKey) {
            await loadMiniLyrics()
        }
    }

    private func loadMiniLyrics() async {
        miniLyrics = []
        guard let song = player.currentSong else { return }
        let identity = song.identityKey
        if DemoMode.isEnabled, DemoMode.isDemoSong(song) {
            miniLyrics = DemoMode.lyrics(for: song)
            return
        }
        if song.source == .plugin {
            if let raw = await MusicFreePluginManager.shared.lyric(for: song) {
                guard !Task.isCancelled, player.currentSong?.identityKey == identity else { return }
                miniLyrics = LyricParser.parse((raw["rawLrc"] as? String) ?? "", translationRaw: raw["translation"] as? String)
            }
            return
        }
        var raw: String?
        if song.source == .kugou, let hash = song.kugouHash {
            raw = await KugouMusicAPI.shared.lyric(hash: hash, duration: song.duration)
        } else if song.source == .qq, let mid = song.qqMid {
            raw = try? await QQMusicAPI.shared.lyric(songmid: mid)
        } else {
            raw = try? await NetEaseAPI.shared.lyric(id: song.id)
        }
        guard let raw else { return }
        guard player.currentSong?.identityKey == identity else { return }
        miniLyrics = LyricParser.parse(raw)
    }
}

enum GlassNowPlayingTransitionID {
    static let surface = "glass-now-playing-surface"
}

private struct GlassTransitionSourceModifier: ViewModifier {
    let namespace: Namespace.ID?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let namespace, #available(iOS 18.0, *) {
            content.matchedTransitionSource(
                id: GlassNowPlayingTransitionID.surface,
                in: namespace
            )
        } else {
            content
        }
    }
}

private extension View {
    @ViewBuilder
    func transitionSource(in namespace: Namespace.ID?) -> some View {
        modifier(GlassTransitionSourceModifier(namespace: namespace))
    }
}
