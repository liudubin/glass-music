import SwiftUI
import UIKit

/// QQ 音乐登录页：网页登录（默认）/ 手动粘贴 Cookie
/// 网页登录：应用内 WKWebView 打开 y.qq.com，登录完成后由用户手动同步 Cookie。
struct QQLoginSheet: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: QQLoginMode = .qr

    enum QQLoginMode: String, CaseIterable, Identifiable {
        case qr = "扫码登录"
        case web = "网页登录"
        case paste = "粘贴Cookie"
        var id: String { rawValue }
    }

    var body: some View {
        let _ = theme.accent
        ZStack {
            GlassBackdrop(frosted: true)
            VStack(spacing: 16) {
                Capsule()
                    .fill(Color.glassComment.opacity(0.3))
                    .frame(width: 38, height: 4)
                    .padding(.top, 12)

                HStack {
                    Text("登录 QQ 音乐")
                        .font(GlassFont.appFont(20, .bold))
                        .foregroundStyle(Color.glassLabel)
                    Spacer()
                    Button {
                        GlassHaptics.tap()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Color.glassComment)
                    }
                    .buttonStyle(GlassPressButtonStyle(scale: 0.9))
                }
                .padding(.horizontal, 24)

                Picker("登录方式", selection: $mode) {
                    ForEach(QQLoginMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)

                Group {
                    switch mode {
                    case .qr:
                        QQQRLoginPanel(onSuccess: { dismiss() })
                    case .web:
                        QQWebLoginPanel(onSuccess: { dismiss() })
                    case .paste:
                        QQCookieImportPanel(onSuccess: { dismiss() })
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

// MARK: - QQ 扫码登录（原生接口：ptqrshow / ptqrlogin，不依赖网页）

struct QQQRLoginPanel: View {
    @EnvironmentObject private var theme: ThemeStore
    let onSuccess: () -> Void

    @State private var qrImage: UIImage?
    @State private var state: QQMusicAuth.ScanState = .waiting
    @State private var loading = true
    @State private var pollTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: "beats.headphones")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(LinearGradient.glassAccent)
            Text("Glass Music")
                .font(GlassFont.appFont(34, .bold))
                .foregroundStyle(Color.glassLabel)
            Text("登录 QQ 音乐，同步你的歌单")
                .font(GlassFont.appFont(14))
                .foregroundStyle(Color.glassComment)

            qrArea
                .frame(width: 250, height: 250)
                .padding(18)
                .background { GlassSurface(shape: RoundedRectangle(cornerRadius: 30, style: .continuous)) }
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .shadow(color: .black.opacity(0.2), radius: 20, y: 10)

            statusView

            Spacer()
        }
        .padding(.horizontal, 28)
        .onAppear { start() }
        .onDisappear { pollTask?.cancel() }
    }

    @ViewBuilder
    private var qrArea: some View {
        ZStack {
            if let qrImage {
                Image(uiImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 220, height: 220)
            } else {
                GlassLoader(size: .compact)
            }
            if isExpired || isError {
                VStack(spacing: 10) {
                    Image(systemName: "arrow.clockwise.circle.fill")
                        .font(.system(size: 34))
                    Text(isError ? errorText : "二维码已过期")
                        .font(GlassFont.appFont(13))
                    GlassButton(title: "刷新", systemName: "arrow.clockwise", prominent: true) {
                        start()
                    }
                }
                .foregroundStyle(Color.glassLabel)
                .frame(width: 210, height: 210)
                .background(.black.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private var statusView: some View {
        Group {
            if loading {
                Text("正在生成二维码…")
                    .font(GlassFont.appFont(13))
                    .foregroundStyle(Color.glassComment)
            } else {
                switch state {
                case .waiting:
                    Label("请使用 QQ 音乐 App 扫码", systemImage: "qrcode.viewfinder")
                        .font(GlassFont.appFont(13))
                        .foregroundStyle(Color.glassComment)
                case .scanned:
                    Label("已扫码，请在手机上确认登录", systemImage: "checkmark.circle")
                        .font(GlassFont.appFont(13))
                        .foregroundStyle(Color.glassSage)
                case .success:
                    Label("登录成功，正在同步歌单…", systemImage: "checkmark.seal.fill")
                        .font(GlassFont.appFont(13))
                        .foregroundStyle(Color.glassSage)
                case .expired:
                    Text("二维码已过期")
                        .font(GlassFont.appFont(13))
                        .foregroundStyle(Color.glassComment)
                case .error(let message):
                    Text(message)
                        .font(GlassFont.appFont(13))
                        .foregroundStyle(Color.red.opacity(0.85))
                        .multilineTextAlignment(.center)
                }
            }
        }
        .frame(height: 44)
    }

    private var isExpired: Bool {
        if case .expired = state { return true }
        return false
    }

    private var isError: Bool {
        if case .error = state { return true }
        return false
    }

    private var errorText: String {
        if case .error(let message) = state { return message }
        return ""
    }

    private func start() {
        pollTask?.cancel()
        loading = true
        qrImage = nil
        state = .waiting
        pollTask = Task { @MainActor in
            do {
                let data = try await QQMusicAuth.shared.fetchQRCode()
                qrImage = UIImage(data: data)
                loading = false
            } catch {
                loading = false
                state = .error("获取二维码失败，请检查网络后重试")
                return
            }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if Task.isCancelled { return }
                do {
                    let next = try await QQMusicAuth.shared.poll()
                    state = next
                    if case .success = next {
                        GlassHaptics.success()
                        ToastCenter.shared.show("QQ 音乐登录成功")
                        Task { await FavoritesStore.shared.syncQQFromCloud() }
                        try? await Task.sleep(nanoseconds: 800_000_000)
                        onSuccess()
                        return
                    }
                    if case .expired = next { return }
                } catch {
                    // 单次轮询失败不打断，继续等
                }
            }
        }
    }
}
