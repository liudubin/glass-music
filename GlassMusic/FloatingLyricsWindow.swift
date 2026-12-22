import SwiftUI

/// 应用内「桌面歌词」悬浮窗：浮在主页 / 搜索 / 音乐库 / 我的 之上，可拖动，显示当前与下一行歌词。
/// iOS 不允许跨 App 的系统级悬浮窗，所以这里是 App 内悬浮窗（锁屏 / 灵动岛的歌词由实时活动负责）。
struct FloatingLyricsWindow: View {
    @EnvironmentObject private var player: PlayerManager
    @EnvironmentObject private var clock: PlaybackClock
    @Binding var showPlayer: Bool
    @AppStorage("glass.floatingLyrics.enabled") private var enabled = true
    @AppStorage("glass.floatingLyrics.x") private var savedX = -1.0
    @AppStorage("glass.floatingLyrics.y") private var savedY = -1.0
    @AppStorage("glass.lyricOffset") private var lyricOffset = 0.0
    @ObservedObject private var lyricsCenter = LyricsCenter.shared
    @State private var dragTranslation: CGSize = .zero

    private var song: Song? { player.currentSong }

    private var lineIndex: Int? {
        LyricTiming.lineIndex(in: lyricsCenter.lines, progress: clock.progress, offset: lyricOffset)
    }

    private var currentLine: String {
        if let index = lineIndex, lyricsCenter.lines.indices.contains(index) {
            let text = lyricsCenter.lines[index].text
            return text.isEmpty ? "♪" : text
        }
        if lyricsCenter.lines.isEmpty { return song?.name ?? "" }
        return "♪"
    }

    private var nextLine: String {
        guard let index = lineIndex, lyricsCenter.lines.indices.contains(index + 1) else { return "" }
        return lyricsCenter.lines[index + 1].text
    }

    var body: some View {
        GeometryReader { geo in
            if enabled, song != nil, !showPlayer {
                let size = geo.size
                let width = min(272, size.width - 28)
                let defaultX = size.width - width / 2 - 14
                let defaultY = size.height * 0.42
                let baseX = savedX >= 0 ? savedX : defaultX
                let baseY = savedY >= 0 ? savedY : defaultY
                let minX = width / 2 + 10
                let maxX = max(minX, size.width - width / 2 - 10)
                let minY: CGFloat = 96
                let maxY = max(minY, size.height - 150)
                let x = min(max(baseX + dragTranslation.width, minX), maxX)
                let y = min(max(baseY + dragTranslation.height, minY), maxY)

                card
                    .frame(width: width)
                    .position(x: x, y: y)
                    .gesture(
                        DragGesture(minimumDistance: 3)
                            .onChanged { value in
                                dragTranslation = value.translation
                            }
                            .onEnded { value in
                                savedX = min(max(baseX + value.translation.width, minX), maxX)
                                savedY = min(max(baseY + value.translation.height, minY), maxY)
                                dragTranslation = .zero
                            }
                    )
            }
        }
        .task(id: song?.identityKey ?? "") {
            await LyricsCenter.shared.load(song)
        }
        .allowsHitTesting(enabled && song != nil && !showPlayer)
    }

    private var card: some View {
        HStack(spacing: 8) {
            Button {
                showPlayer = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(currentLine)
                        .font(GlassFont.appFont(14, .semibold))
                        .foregroundStyle(Color.glassLabel)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    if !nextLine.isEmpty {
                        Text(nextLine)
                            .font(GlassFont.appFont(10.5))
                            .foregroundStyle(Color.glassComment)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                GlassHaptics.tap()
                player.togglePlayPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.glassLabel)
                    .frame(width: 30, height: 30)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)

            Button {
                GlassHaptics.tap()
                enabled = false
                ToastCenter.shared.show("已关闭悬浮歌词，可在「播放设置」重新打开")
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Color.glassComment)
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            GlassPane(shape: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 0.6)
        }
        .glassCardShadow(radius: 10, y: 4)
    }
}
