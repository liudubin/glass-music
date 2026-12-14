import SwiftUI

// MARK: - 榜单 / 今日推荐详情页共用组件（大图头 + 操作栏 + 内联搜索）

/// 大图头：封面 + 底部渐隐 + 居中标题 / 副标题 / 曲数
struct MediaHeroHeader: View {
    let coverURL: URL?
    let title: String
    let subtitle: String
    let count: Int

    var body: some View {
        ZStack(alignment: .bottom) {
            coverLayer
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.62), location: 0),
                    .init(color: .black.opacity(0.14), location: 0.5),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .bottom, endPoint: .top
            )
            VStack(spacing: 7) {
                Text(title)
                    .font(.system(size: 26, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("\(subtitle) · \(count) 首")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .shadow(color: .black.opacity(0.4), radius: 6, y: 1)
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder
    private var coverLayer: some View {
        if let coverURL {
            AsyncImage(url: coverURL) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFill()
                } else {
                    placeholder
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        LinearGradient(
            colors: [Color(red: 0.30, green: 0.34, blue: 0.58), Color(red: 0.56, green: 0.24, blue: 0.44)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
        .overlay {
            Image(systemName: "music.note")
                .font(.system(size: 80, weight: .light))
                .foregroundStyle(.white.opacity(0.32))
        }
    }
}

/// 操作栏：随机（圆）+ 播放（胶囊）+ 下载（圆）
struct MediaActionBar: View {
    @EnvironmentObject private var player: PlayerManager
    let songs: [Song]

    var body: some View {
        HStack(spacing: 22) {
            roundButton(systemName: "shuffle") {
                guard !songs.isEmpty else { return }
                BeansHaptics.tap()
                player.play(songs: songs, startAt: Int.random(in: 0..<songs.count))
            }
            Button {
                guard !songs.isEmpty else { return }
                BeansHaptics.tap()
                player.play(songs: songs, startAt: 0)
            } label: {
                Label("播放", systemImage: "play.fill")
                    .font(BeansFont.appFont(15, .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 30)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.beansAmber))
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.96))
            roundButton(systemName: "arrow.down") {
                downloadAll()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
    }

    private func roundButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.beansLabel)
                .frame(width: 46, height: 46)
                .background { BeansSurface(shape: Circle()) }
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.92))
    }

    private func downloadAll() {
        guard !songs.isEmpty else { return }
        let quality = ThirdPartyAudioQuality.downloadCurrent
        BeansHaptics.medium()
        ToastCenter.shared.show("开始下载 \(songs.count) 首（\(quality.displayName)）")
        Task {
            var ok = 0
            for song in songs {
                let result = await DownloadManager.shared.download(song: song, quality: quality)
                if case .success = result { ok += 1 }
            }
            await MainActor.run {
                ToastCenter.shared.show(ok > 0 ? "已下载 \(ok) 首" : "下载失败，请检查网络后重试", duration: 3)
            }
        }
    }
}

/// 内联搜索框：放大镜 + 输入 + 星标（清空按钮）
struct MediaSearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15))
                .foregroundStyle(Color.beansComment)
            TextField(beansLocalized("搜索歌曲", "Search songs"), text: $text)
                .font(BeansFont.appFont(14))
                .foregroundStyle(Color.beansLabel)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.beansComment)
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: "star")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.beansAmber)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background { BeansSurface(shape: Capsule()) }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }
}

/// 分隔线
struct MediaDetailDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.beansLabel.opacity(0.10))
            .frame(height: 1)
            .padding(.horizontal, 16)
            .padding(.top, 16)
    }
}
