import SwiftUI
import UIKit

// MARK: - 榜单 / 今日推荐详情页（全宽方图 + 渐隐）

/// 详情页背景：跟随全局自定义壁纸 / 背景色（与音乐库、搜索、我的页面一致），
/// 「同步到全部页面」关闭或未设置自定义背景时回落到默认氛围渐变。
/// 2.1.9 之前这里是写死的深黑色整页，导致用户换了壁纸只有榜单页不跟随。
struct MediaDetailBackground: View {
    @EnvironmentObject private var theme: ThemeStore

    var body: some View {
        GlassBackdrop(customColor: theme.backgroundSyncAll ? theme.customBackground : nil)
    }
}

/// 大图头：全宽正方形封面 + 向下渐隐溶入页面背景 + 居中标题 / 平台 / 曲数
struct MediaHeroHeader: View {
    let coverURL: URL?
    let title: String
    let subtitle: String
    let count: Int
    /// 没有整张封面时（今日推荐 / 合集）用前四首歌的封面拼 2×2 大图，比一个巨大的音符占位有内容
    var collageURLs: [URL] = []

    /// 大图边长：手机全宽；iPad / 台前调度等宽窗口下封顶，避免整屏都是封面
    private var heroWidth: CGFloat { min(UIScreen.main.bounds.width, 520) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                // 封面底部用遮罩渐隐，让方图溶进自定义背景，而不是硬切到某种页面底色
                coverLayer
                    .frame(width: heroWidth, height: heroWidth)
                    .clipped()
                    .mask {
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 0.62),
                                .init(color: .black.opacity(0.0), location: 1.0),
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                    }

                // 底部压暗：给白色标题留出可读性，不依赖固定页面色
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.0), location: 0.5),
                        .init(color: .black.opacity(0.55), location: 0.82),
                        .init(color: .black.opacity(0.78), location: 1.0),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(maxWidth: .infinity)
                .frame(width: heroWidth, height: heroWidth)

                VStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 30, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    Text(subtitle)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                    Text("\(count) 首")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
            }
            .frame(width: heroWidth, height: heroWidth)

            // 大图到列表的过渡：深色从大图底部再往下延伸一段再消散，标题区和歌曲列表之间是连续的渐变而不是硬切
            LinearGradient(
                colors: [.black.opacity(0.6), .black.opacity(0.0)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(width: heroWidth, height: 40)
        }
        .frame(maxWidth: .infinity)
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
        } else if !collageURLs.isEmpty {
            collage
        } else {
            placeholder
        }
    }

    /// 2×2 封面拼贴：每格固定半个大图边长，缺图用中性底色
    private var collage: some View {
        let urls = Array(collageURLs.prefix(4))
        let half = heroWidth / 2
        return ZStack {
            ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                collageCell(url: url, size: half)
                    .frame(width: heroWidth, height: heroWidth, alignment: Self.collageAlignment[index])
            }
        }
        .frame(width: heroWidth, height: heroWidth)
        .background(Color.beansLabel.opacity(0.06))
    }

    private static let collageAlignment: [Alignment] = [.topLeading, .topTrailing, .bottomLeading, .bottomTrailing]

    private func collageCell(url: URL, size: CGFloat) -> some View {
        AsyncImage(url: url) { phase in
            if case .success(let image) = phase {
                image.resizable().scaledToFill()
            } else {
                Rectangle().fill(Color.beansLabel.opacity(0.08))
            }
        }
        .frame(width: size, height: size)
        .clipped()
    }

    private var placeholder: some View {
        LinearGradient(
            colors: [Color(red: 0.30, green: 0.34, blue: 0.58), Color(red: 0.56, green: 0.24, blue: 0.44)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
        .overlay {
            Image(systemName: "music.note")
                .font(.system(size: 96, weight: .light))
                .foregroundStyle(.white.opacity(0.30))
        }
    }
}

/// 操作栏：随机（圆）+ 播放（白色胶囊）+ 下载（圆）
struct MediaActionBar: View {
    @EnvironmentObject private var player: PlayerManager
    let songs: [Song]

    var body: some View {
        HStack(spacing: 26) {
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
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text("播放")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundStyle(.black)
                .frame(width: 176, height: 50)
                .background(Capsule().fill(.white))
                .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.96))
            roundButton(systemName: "arrow.down") {
                downloadAll()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 18)
    }

    private func roundButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.beansLabel)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Color.beansGlassFill.opacity(0.6)))
                .overlay(Circle().strokeBorder(Color.beansLabel.opacity(0.10), lineWidth: 0.6))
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

/// 简介（左对齐）
struct MediaDetailDescription: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Color.beansComment)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 16)
    }
}

/// 内联搜索行：放大镜 + 输入 + 星标（清空按钮）
struct MediaSearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16))
                .foregroundStyle(Color.beansComment)
            TextField(beansLocalized("搜索歌曲", "Search songs"), text: $text)
                .font(.system(size: 15))
                .foregroundStyle(Color.beansLabel)
                .tint(Color.beansAmber)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.beansComment)
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: "star")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.beansLabel.opacity(0.75))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.beansGlassFill.opacity(0.55)))
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }
}

/// 分隔线
struct MediaDetailDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.beansComment.opacity(0.15))
            .frame(height: 1)
            .padding(.horizontal, 16)
            .padding(.top, 16)
    }
}

extension View {
    /// iOS 16+：隐藏导航栏背景（让封面延伸到状态栏下方）
    @ViewBuilder
    func hideNavigationBarBackground() -> some View {
        if #available(iOS 16.0, *) {
            self.toolbarBackground(.hidden, for: .navigationBar)
        } else {
            self
        }
    }

    /// 完全隐藏系统导航栏（详情页改用自定义透明顶栏）
    @ViewBuilder
    func hideSystemNavigationBar() -> some View {
        if #available(iOS 16.0, *) {
            self.toolbar(.hidden, for: .navigationBar)
                .beansEnableInteractivePop()
                .beansRightEdgeSwipeBack()
        } else {
            self.navigationBarHidden(true)
                .beansEnableInteractivePop()
                .beansRightEdgeSwipeBack()
        }
    }
}

/// 详情页透明顶栏：左侧返回、右侧头像
struct MediaDetailTopBar: View {
    @ObservedObject private var avatarStore = ProfileAvatarStore.shared
    let avatarURL: URL?
    let onBack: () -> Void
    let onAvatar: () -> Void

    var body: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background {
                        ZStack {
                            Circle().fill(.ultraThinMaterial)
                            Circle().fill(Color.black.opacity(0.22))
                        }
                    }
                    .overlay {
                        Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
                    }
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.92))
            .accessibilityIdentifier("detail-back")

            Spacer()

            Button(action: onAvatar) {
                ZStack {
                    Circle().fill(Color.black.opacity(0.22))
                    if let image = ProfileAvatarStore.loadImage() {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .clipShape(Circle())
                    } else if let avatarURL {
                        AsyncImage(url: avatarURL) { phase in
                            if case .success(let image) = phase {
                                image.resizable().scaledToFill()
                            } else {
                                avatarPlaceholderIcon
                            }
                        }
                        .clipShape(Circle())
                    } else {
                        avatarPlaceholderIcon
                    }
                }
                .frame(width: 42, height: 42)
                .overlay {
                    Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
                }
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.92))
            .accessibilityIdentifier("detail-avatar")
        }
    }

    private var avatarPlaceholderIcon: some View {
        Image(systemName: "person.crop.circle.fill")
            .font(.system(size: 26))
            .foregroundStyle(.white.opacity(0.85))
    }
}
