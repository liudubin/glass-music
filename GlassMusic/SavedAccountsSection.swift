import SwiftUI

/// 某个平台已保存的账号列表：显示当前账号、切换、移除。
struct SavedAccountsSection: View {
    let platform: SearchProvider

    @EnvironmentObject private var auth: AuthStore
    @ObservedObject private var store = AccountStore.shared
    @ObservedObject private var qqAuth = QQMusicAuth.shared
    @ObservedObject private var kugouAuth = KugouMusicAuth.shared
    @State private var switchingID: UUID?
    @State private var pendingRemove: StoredAccount?

    private var isLoggedIn: Bool {
        switch platform {
        case .netease: return auth.isLoggedIn
        case .qq: return qqAuth.isLoggedIn
        case .kugou: return kugouAuth.isLoggedIn
        }
    }

    var body: some View {
        let list = store.accounts(for: platform)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("已保存账号 · \(list.count)")
                    .font(BeansFont.appFont(12, .semibold))
                    .foregroundStyle(Color.beansComment)
                    .padding(.horizontal, 4)
                ForEach(list) { account in
                    row(account)
                }
            }
            .confirmationDialog("移除此账号？", isPresented: Binding(get: { pendingRemove != nil }, set: { if !$0 { pendingRemove = nil } }), titleVisibility: .visible) {
                Button("移除", role: .destructive) {
                    if let account = pendingRemove { remove(account) }
                    pendingRemove = nil
                }
                Button("取消", role: .cancel) { pendingRemove = nil }
            } message: {
                Text("只删除本机保存的登录态，不影响平台账号本身。")
            }
        }
    }

    private func row(_ account: StoredAccount) -> some View {
        let isCurrent = account.isActive && isLoggedIn
        return HStack(spacing: 10) {
            ZStack {
                Circle().fill(Color.beansGlassFill)
                if let url = account.avatarURL {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Image(systemName: "person.fill").font(.system(size: 13)).foregroundStyle(Color.beansComment)
                        }
                    }
                    .clipShape(Circle())
                } else {
                    Image(systemName: "person.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.beansComment)
                }
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(account.nickname.isEmpty ? "已保存账号" : account.nickname)
                        .font(BeansFont.appFont(14, .semibold))
                        .foregroundStyle(Color.beansLabel)
                        .lineLimit(1)
                    if isCurrent {
                        Text("当前")
                            .font(BeansFont.appFont(9, .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.beansAmber))
                    }
                    if let badge = account.vipBadge {
                        VIPBadgeView(text: badge)
                    }
                }
                Text("添加于 \(account.addedAt.formatted(.dateTime.month().day()))")
                    .font(BeansFont.appFont(11))
                    .foregroundStyle(Color.beansComment)
            }
            Spacer(minLength: 8)
            if switchingID == account.id {
                ProgressView().tint(Color.beansAmber)
            } else if !isCurrent {
                Button {
                    BeansHaptics.tap()
                    switchTo(account)
                } label: {
                    Text("切换")
                        .font(BeansFont.appFont(12, .semibold))
                        .foregroundStyle(Color.beansAmber)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background { BeansSurface(shape: Capsule()) }
                }
                .buttonStyle(GlassPressButtonStyle(scale: 0.95))
                .accessibilityIdentifier("account-switch-\(account.accountKey)")
            }
            Button {
                BeansHaptics.tap()
                pendingRemove = account
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.beansComment)
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.9))
            .accessibilityLabel("移除账号")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background {
            BeansGlass(shape: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func switchTo(_ account: StoredAccount) {
        switchingID = account.id
        Task { @MainActor in
            defer { switchingID = nil }
            do {
                try await AccountStore.shared.switchTo(account, auth: auth)
                ToastCenter.shared.show("已切换到 \(account.nickname.isEmpty ? platform.rawValue : account.nickname)")
            } catch {
                ToastCenter.shared.show("切换失败：\(error.localizedDescription)")
            }
        }
    }

    private func remove(_ account: StoredAccount) {
        let wasCurrent = account.isActive && isLoggedIn
        if wasCurrent {
            switch platform {
            case .netease:
                auth.logout()
                WebLoginDataCleaner.clearNetEase()
            case .qq:
                qqAuth.logout()
                WebLoginDataCleaner.clearQQMusic()
            case .kugou:
                kugouAuth.logout()
                WebLoginDataCleaner.clearKugou()
            }
        }
        store.remove(account)
        ToastCenter.shared.show(wasCurrent ? "已移除并退出 \(account.nickname)" : "已移除 \(account.nickname)")
    }
}
