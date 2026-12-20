import SwiftUI
import UIKit

// MARK: - 榜单 / 今日推荐详情页（深色大图版式：全宽方图 + 渐隐 + 深色整页）

/// 深色整页背景；传了 accent（封面主色）时在头图下沿之后铺同色渐变，再向下淡回深色
struct MediaDetailBackground: View {
    var accent: Color? = nil
    private let base = Color(red: 0.07, green: 0.07, blue: 0.08)

    var body: some View {
        GeometryReader { geo in
            let h = max(geo.size.height, 1)
            // 头图是顶部全宽正方形（边长 = 屏宽），按它底边的真实比例位置对齐渐变起点，
            // 这样不同机型上都是「头图底 = 纯深色 → 下沿开始出现封面主色 → 向下淡回深色」，无硬边
            let heroBottom = min(0.70, max(0.20, UIScreen.main.bounds.width / h))
            ZStack {
                base
                if let accent {
                    LinearGradient(
                        stops: [
                            .init(color: base, location: 0),
                            .init(color: base, location: heroBottom),
                            .init(color: accent.opacity(0.38), location: min(1, heroBottom + 0.10)),
                            .init(color: accent.opacity(0.22), location: min(1, heroBottom + 0.26)),
                            .init(color: accent.opacity(0.10), location: min(1, heroBottom + 0.44)),
                            .init(color: base, location: 1.0),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// 大图头：全宽正方形封面 + 从下部渐隐到页面底色 + 居中标题 / 平台 / 曲数
struct MediaHeroHeader: View {
    let coverURL: URL?
    let title: String
    let subtitle: String
    let count: Int

    var body: some View {
        ZStack(alignment: .bottom) {
            coverLayer
                .frame(maxWidth: .infinity)
                .frame(height: UIScreen.main.bounds.width)
                .clipped()

            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.0), location: 0.40),
                    .init(color: .black.opacity(0.55), location: 0.72),
                    .init(color: Color(red: 0.07, green: 0.07, blue: 0.08), location: 1.0),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .frame(maxWidth: .infinity)
            .frame(height: UIScreen.main.bounds.width)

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
                GlassHaptics.tap()
                player.play(songs: songs, startAt: Int.random(in: 0..<songs.count))
            }
            Button {
                guard !songs.isEmpty else { return }
                GlassHaptics.tap()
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
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Color.white.opacity(0.14)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.92))
    }

    private func downloadAll() {
        guard !songs.isEmpty else { return }
        let quality = ThirdPartyAudioQuality.downloadCurrent
        GlassHaptics.medium()
        ToastCenter.shared.show("开始下载 \(songs.count) 首（\(quality.displayName)）")
        Task {
            await MainActor.run { DownloadProgressCenter.shared.beginBatch(total: songs.count) }
            var ok = 0
            for song in songs {
                let result = await DownloadManager.shared.download(song: song, quality: quality)
                if case .success = result { ok += 1 }
            }
            await MainActor.run {
                DownloadProgressCenter.shared.endBatch()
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
            .foregroundStyle(.white.opacity(0.75))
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
                .foregroundStyle(.white.opacity(0.55))
            TextField(glassLocalized("搜索歌曲", "Search songs"), text: $text)
                .font(.system(size: 15))
                .foregroundStyle(.white)
                .tint(.white)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: "star")
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }
}

/// 分隔线
struct MediaDetailDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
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
                .glassEnableInteractivePop()
                .glassRightEdgeSwipeBack()
        } else {
            self.navigationBarHidden(true)
                .glassEnableInteractivePop()
                .glassRightEdgeSwipeBack()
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
