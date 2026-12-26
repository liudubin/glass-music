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

    private var statusText: String {
        switch state {
        case .waiting: return "请使用手机 QQ 扫码登录 QQ 音乐"
        case .scanned: return "已扫码，请在手机上确认登录"
        case .success: return "登录成功"
        case .expired: return "二维码已过期，点击二维码刷新"
        case .error(let message): return message
        }
    }

    private var statusColor: Color {
        switch state {
        case .scanned, .success: return Color.glassSage
        case .error: return Color.red.opacity(0.85)
        default: return Color.glassComment
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 0)

            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white)
                    .frame(width: 230, height: 230)
                    .shadow(color: .black.opacity(0.12), radius: 12, y: 4)

                if let qrImage {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 200, height: 200)
                        .opacity(isExpired ? 0.25 : 1)
                } else if loading {
                    ProgressView().tint(Color.glassAmber)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 26))
                        Text("获取二维码失败")
                            .font(GlassFont.appFont(12))
                    }
                    .foregroundStyle(Color.glassComment)
                }

                if isExpired || (!loading && qrImage == nil) {
                    Button {
                        start()
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 20, weight: .semibold))
                            Text("点击刷新")
                                .font(GlassFont.appFont(12, .semibold))
                        }
                        .foregroundStyle(Color.glassLabel)
                        .padding(12)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .onTapGesture { if isExpired { start() } }

            Text(statusText)
                .font(GlassFont.appFont(13, .medium))
                .foregroundStyle(statusColor)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { start() }
        .onDisappear { pollTask?.cancel() }
    }

    private var isExpired: Bool {
        if case .expired = state { return true }
        return false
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
