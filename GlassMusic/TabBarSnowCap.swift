import SwiftUI
import UIKit

/// 系统 TabBar（iOS 26+ 悬浮底栏）在窗口坐标系里的 frame —— 供「底栏上沿积雪」定位用。
///
/// TabBar 的位置会变：滚动时系统会把 Tab 栏收成小胶囊（.tabBarMinimizeBehavior）、
/// 迷你播放器（tabViewBottomAccessory）出现/消失、转屏…… SwiftUI 的 updateUIViewController
/// 不会在这些时候被调用，所以这里挂一个主线程定时器（0.15s，common 模式，滚动时照样跑）
/// 直接读 tabBar 在窗口里的位置，变了就发布 → 雪堆跟着走。
final class TabBarFrameStore: ObservableObject {
    static let shared = TabBarFrameStore()
    @Published private(set) var frame: CGRect = .zero

    private weak var tabBar: UITabBar?
    private var timer: Timer?

    /// TabBarAppearanceConfigurator 每次 apply 时把 tabBar 传进来（幂等）。
    func attach(_ tabBar: UITabBar) {
        if self.tabBar === tabBar, timer != nil { return }
        self.tabBar = tabBar
        refresh()
        startTimerIfNeeded()
    }

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(t, forMode: .common)   // common：滚动时也照常触发
        timer = t
    }

    private func refresh() {
        guard let tabBar, tabBar.window != nil else { return }
        update(tabBar.convert(tabBar.bounds, to: nil))
    }

    /// 只在真的变了才发布，避免 updateUIViewController → 发布 → 再 update 的循环。
    func update(_ r: CGRect) {
        guard abs(r.minX - frame.minX) > 0.5 || abs(r.minY - frame.minY) > 0.5
            || abs(r.width - frame.width) > 0.5 || abs(r.height - frame.height) > 0.5 else { return }
        frame = r
    }
}

/// 雪堆形状：底边平直（贴在栏上沿），顶边是高低不一的雪包。
/// 用两个不同频率的正弦叠出「不规则堆雪」的轮廓，不依赖随机数（每帧一致、不会闪）。
struct SnowMoundShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: 0, y: h))
        let steps = 56
        // 顶边从右往左走
        for i in 0...steps {
            let t = Double(i) / Double(steps)        // 0 → 1（从右到左）
            let s1 = sin(t * .pi * 5.3 + 0.8) * 0.5 + 0.5
            let s2 = sin(t * .pi * 11.7 + 2.1) * 0.5 + 0.5
            let bump = s1 * 0.78 + s2 * 0.22
            let x = w * CGFloat(1 - t)
            let y = h * CGFloat(0.18 + 0.82 * bump)   // 0.18h ~ h：低处几乎贴底，高处是雪包
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        return p
    }
}

/// 贴在底部 Tab 栏上沿的积雪堆积（圣诞氛围，随「圣诞飘雪」开关一起）
struct TabBarSnowPile: View {
    /// 系统 TabBar 在窗口坐标系里的 frame
    let frame: CGRect
    var height: CGFloat = 20

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            let w = frame.width
            SnowMoundShape()
                .fill(LinearGradient(colors: [Color.white.opacity(0.97), Color.white.opacity(0.84)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .bottom) {
                    // 雪和栏交界处一点冷灰阴影，让雪堆看起来是"压"在栏上的
                    LinearGradient(colors: [.clear, .black.opacity(0.10)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 5)
                }
                .frame(width: w, height: height)
                // 雪堆底边贴着 TabBar 上沿并略微压上去 4pt
                .position(x: frame.midX - origin.x, y: frame.minY - origin.y + 4 - height / 2)
                .shadow(color: .black.opacity(0.10), radius: 3, y: 1)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
