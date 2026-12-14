import SwiftUI
import WebKit

// MARK: - 酷狗电脑版网页登录
// WKWebView 以桌面 Safari UA 打开 www.kugou.com，用户在网页里扫码 / 手机号 / 微信登录后，
// 应用每隔 1.5 秒读取 .kugou.com 的 Cookie；读到登录态（t / k）即解析账号并保存。

struct KugouWebLoginSheet: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss

    enum LoginMode: String, CaseIterable, Identifiable {
        case web = "网页登录"
        case qr = "扫码登录"
        var id: String { rawValue }
    }

    @State private var mode: LoginMode = .web
    @State private var lastSyncedToken = ""

    var body: some View {
        let _ = theme.accent
        ZStack {
            GlassBackdrop(customColor: theme.backgroundSyncAll ? theme.customBackground : nil)
            VStack(spacing: 14) {
                Capsule()
                    .fill(Color.beansComment.opacity(0.3))
                    .frame(width: 38, height: 4)
                    .padding(.top, 12)

                HStack {
                    Text("登录酷狗音乐")
                        .font(BeansFont.appFont(20, .bold))
                        .foregroundStyle(Color.beansLabel)
                    Spacer()
                    Button {
                        BeansHaptics.tap()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Color.beansComment)
                    }
                    .buttonStyle(GlassPressButtonStyle(scale: 0.9))
                }
                .padding(.horizontal, 24)

                Picker("登录方式", selection: $mode) {
                    ForEach(LoginMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)

                switch mode {
                case .web:
                    KugouWebLoginPanel(lastSyncedToken: $lastSyncedToken) { dismiss() }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .qr:
                    KugouLoginSheet()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }
}

struct KugouWebLoginPanel: View {
    @Binding var lastSyncedToken: String
    let onSuccess: () -> Void

    @State private var pageLoaded = false
    @State private var syncing = false
    @State private var message = ""

    private let pollTimer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 10) {
            Text("在下方电脑版网页中登录酷狗音乐（扫码 / 手机号 / 微信均可），登录成功后自动同步")
                .font(BeansFont.appFont(12))
                .foregroundStyle(Color.beansComment)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)

            ZStack {
                KugouWebView(onLoaded: { pageLoaded = true })
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
                    .padding(.horizontal, 20)

                if !pageLoaded {
                    ProgressView("正在加载酷狗音乐…")
                        .tint(Color.beansAmber)
                }
            }
            .frame(maxHeight: .infinity)

            if !message.isEmpty {
                Text(message)
                    .font(BeansFont.appFont(12))
                    .foregroundStyle(message.hasPrefix("✓") ? Color.beansSage : Color.red.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }

            Button {
                syncNow()
            } label: {
                HStack(spacing: 6) {
                    if syncing {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                    Text(syncing ? "正在读取登录状态…" : "同步登录状态")
                }
                .font(BeansFont.appFont(14, .semibold))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.beansAmber, in: Capsule())
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.96))
            .disabled(syncing)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .onReceive(pollTimer) { _ in
            guard pageLoaded, !syncing else { return }
            autoPoll()
        }
    }

    /// 自动轮询：读到新的登录 token 才触发同步，避免反复请求
    private func autoPoll() {
        readCookies { dict in
            guard let token = Self.token(in: dict), !token.isEmpty, token != lastSyncedToken else { return }
            lastSyncedToken = token
            syncNow()
        }
    }

    private func syncNow() {
        syncing = true
        message = ""
        readCookies { dict in
            guard let token = Self.token(in: dict), !token.isEmpty else {
                syncing = false
                message = "未检测到登录态，请先在网页中完成酷狗登录"
                return
            }
            Task { @MainActor in
                defer { syncing = false }
                if let info = await KugouMusicAPI.shared.webUserInfo(token: token, key: dict["k"] ?? "", cookies: dict) {
                    KugouMusicAuth.shared.prepareDevice()
                    KugouMusicAuth.shared.saveLogin(
                        userId: info.userId,
                        token: token,
                        nickname: info.nickname,
                        avatar: info.avatar,
                        vipType: info.vipType
                    )
                    message = "✓ 酷狗登录成功：\(info.nickname)"
                    BeansHaptics.success()
                    ToastCenter.shared.show("酷狗音乐已登录：\(info.nickname)")
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    onSuccess()
                } else {
                    message = "已读取到登录 Cookie，但无法解析账号信息；请切换到「扫码登录」"
                }
            }
        }
    }

    private static func token(in dict: [String: String]) -> String? {
        for key in ["t", "token", "kg_token", "user_token"] {
            if let value = dict[key], !value.isEmpty { return value }
        }
        return nil
    }

    /// 从 WKWebView 默认 Cookie 存储读取酷狗登录态 Cookie
    private func readCookies(_ completion: @escaping ([String: String]) -> Void) {
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
            var dict: [String: String] = [:]
            for cookie in cookies where cookie.domain.contains("kugou.com") {
                dict[cookie.name] = cookie.value
            }
            DispatchQueue.main.async {
                completion(dict)
            }
        }
    }
}

// MARK: - WKWebView 封装（桌面版 www.kugou.com）

struct KugouWebView: UIViewRepresentable {
    let onLoaded: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onLoaded: onLoaded)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
        webView.navigationDelegate = context.coordinator
        if let url = URL(string: "https://www.kugou.com/") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let onLoaded: () -> Void

        init(onLoaded: @escaping () -> Void) {
            self.onLoaded = onLoaded
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.onLoaded()
            }
        }
    }
}
