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
    /// 真正可见的悬浮胶囊（窗口坐标）：取底部 tab 按钮的并集再外扩一点。
    /// 雪堆要贴在这个胶囊的上沿，而不是整个 UITabBar（那会把迷你播放器区域也算进来）。
    @Published private(set) var capsule: CGRect = .zero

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
        let full = tabBar.convert(tabBar.bounds, to: nil)
        update(full)
        updateCapsule(Self.capsuleFrame(of: tabBar, fallback: full))
    }

    /// 悬浮胶囊的窗口 frame：取 tab 按钮（UIControl，且位于栏的下半部）的并集，外扩 14/10。
    private static func capsuleFrame(of tabBar: UITabBar, fallback: CGRect) -> CGRect {
        var all: [CGRect] = []
        func walk(_ v: UIView) {
            for sub in v.subviews {
                if let c = sub as? UIControl, !c.isHidden, c.alpha > 0 {
                    let f = c.convert(c.bounds, to: nil)
                    if f.width > 20, f.height > 20, f.width < 140 { all.append(f) }
                }
                walk(sub)
            }
        }
        walk(tabBar)
        // 只取最靠下的一簇控件 = tab 胶囊里的按钮；
        // 迷你播放器（tabViewBottomAccessory）那行在上方，midY 更小，会被排除
        let maxMidY = all.map { $0.midY }.max() ?? 0
        var union: CGRect = .null
        for f in all where f.midY > maxMidY - 30 {
            union = union.isNull ? f : union.union(f)
        }
        let screenW = tabBar.window?.bounds.width ?? UIScreen.main.bounds.width
        if union.isNull || union.width < 80 || union.width > screenW * 0.9 {
            // 量不准（比如滚动时 tab bar 收成小胶囊、按钮不在了）→ 用居中的胶囊兜底
            let w = min(screenW - 44, 372)
            return CGRect(x: (screenW - w) / 2, y: fallback.maxY - 96, width: w, height: 62)
        }
        return union.insetBy(dx: -14, dy: -10)
    }

    private func updateCapsule(_ r: CGRect) {
        guard abs(r.minX - capsule.minX) > 0.5 || abs(r.minY - capsule.minY) > 0.5
            || abs(r.width - capsule.width) > 0.5 || abs(r.height - capsule.height) > 0.5 else { return }
        capsule = r
    }

    /// 只在真的变了才发布，避免 updateUIViewController → 发布 → 再 update 的循环。
    func update(_ r: CGRect) {
        guard abs(r.minX - frame.minX) > 0.5 || abs(r.minY - frame.minY) > 0.5
            || abs(r.width - frame.width) > 0.5 || abs(r.height - frame.height) > 0.5 else { return }
        frame = r
    }
}

/// 胶囊顶部裁切：上边两角按胶囊圆角向下收，底边平。让雪带两端贴着胶囊的圆角。
struct PillTopClip: Shape {
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        let r = min(radius, rect.height, rect.width / 2)
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.maxY))
        p.addLine(to: CGPoint(x: 0, y: r))
        p.addArc(center: CGPoint(x: r, y: r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX - r, y: 0))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: r), radius: r, startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// 雪堆形状：底边平直（贴在栏上沿），顶边是几座圆润的宽雪包。
/// 低频正弦叠出高低，再用二次贝塞尔把折线抹圆——不再有原来那种锯齿感。
struct SnowMoundShape: Shape {
    /// 0...1：从薄薄一层 → 慢慢堆厚（雪包跟着变高变圆）
    var progress: Double = 1

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let steps = 44
        var pts: [CGPoint] = []
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            // 三座宽窄不一的雪包（低频），合起来 0...1
            let a = sin(t * .pi * 2.1 + 0.5) * 0.5 + 0.5
            let b = sin(t * .pi * 3.7 + 1.9) * 0.5 + 0.5
            let c = sin(t * .pi * 6.3 + 3.1) * 0.5 + 0.5
            let bump = min(1, max(0, a * 0.55 + b * 0.30 + c * 0.15))
            // 刚开下时只是薄薄一层（雪包很矮），progress→1 才慢慢鼓起来
            let crest = 0.34 + 0.66 * bump * (0.30 + 0.70 * progress)
            pts.append(CGPoint(x: w * CGFloat(t), y: h * CGFloat(1 - crest)))
        }
        var p = Path()
        p.move(to: CGPoint(x: 0, y: h))
        p.addLine(to: pts[0])
        if pts.count > 2 {
            for i in 1..<(pts.count - 1) {
                let mid = CGPoint(x: (pts[i].x + pts[i + 1].x) / 2, y: (pts[i].y + pts[i + 1].y) / 2)
                p.addQuadCurve(to: mid, control: pts[i])
            }
        }
        p.addLine(to: pts[pts.count - 1])
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        return p
    }
}

/// 贴在底部 Tab 栏上沿的积雪堆积（圣诞氛围，随「圣诞飘雪」开关一起）
/// 会慢慢变厚：每秒钟涨一点，4 分钟堆满；进度用 @AppStorage 记着，重启也不丢。
struct TabBarSnowPile: View {
    /// 系统 TabBar 在窗口坐标系里的 frame
    let frame: CGRect
    /// 最厚时的高度
    var maxHeight: CGFloat = 24
    /// 0...1 积雪进度（慢慢变厚）
    @AppStorage("glass.snowAccum") private var accum: Double = 0

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            let w = frame.width
            let progress = min(1, max(0, accum))
            // 起步也有 9pt，不会是一根细线
            let h = 9 + (maxHeight - 9) * CGFloat(progress)
            SnowMoundShape(progress: progress)
                .fill(LinearGradient(colors: [Color.white.opacity(0.98), Color.white.opacity(0.86)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .bottom) {
                    // 雪和栏交界处一点冷灰阴影，让雪堆看起来是"压"在栏上的
                    LinearGradient(colors: [.clear, .black.opacity(0.10)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 5)
                }
                .frame(width: w, height: h)
                // 上边两角按胶囊圆角向下收（雪带两端贴着胶囊的圆角）
                .clipShape(PillTopClip(radius: frame.height / 2))
                // 雪堆底边贴着胶囊上沿并略微压上去 4pt
                .position(x: frame.midX - origin.x, y: frame.minY - origin.y + 4 - h / 2)
                .shadow(color: .black.opacity(0.10), radius: 3, y: 1)
                .animation(.easeInOut(duration: 1.2), value: accum)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if !SnowfallPreference.isEnabled {
                    if accum != 0 { accum = 0 }          // 关掉飘雪 → 雪化掉
                } else if accum < 1 {
                    accum = min(1, max(accum, 0.12) + 1.0 / 240.0)  // 4 分钟慢慢堆满；起步至少 0.12
                }
            }
        }
    }
}
