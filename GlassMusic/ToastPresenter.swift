import SwiftUI
import UIKit

/// 全局 Toast 窗口：把轻提示显示在所有 fullScreenCover / sheet 之上
@MainActor
final class ToastPresenter {
    static let shared = ToastPresenter()
    private var window: UIWindow?
    private var hosting: UIHostingController<AnyView>?
    private var dismissWork: DispatchWorkItem?

    private init() {}

    func show(_ text: String, duration: Double) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        ensureWindow(scene: scene)
        window?.isHidden = false
        let view = AnyView(
            VStack {
                Spacer()
                Text(text)
                    .font(GlassFont.appFont(14, .medium))
                    .foregroundStyle(Color.glassLabel)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background {
                        Capsule()
                            .fill(.ultraThinMaterial)
                            .overlay {
                                Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.8)
                            }
                    }
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
                    .padding(.horizontal, 30)
                    .padding(.bottom, 92)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
        )
        hosting?.rootView = view
        dismissWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.hosting?.rootView = AnyView(EmptyView())
            self?.window?.isHidden = true
        }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    private func ensureWindow(scene: UIWindowScene) {
        guard window == nil else { return }
        let w = UIWindow(windowScene: scene)
        w.windowLevel = UIWindow.Level.alert + 1
        w.backgroundColor = .clear
        w.isUserInteractionEnabled = false
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        host.view.backgroundColor = .clear
        w.rootViewController = host
        window = w
        hosting = host
    }
}
