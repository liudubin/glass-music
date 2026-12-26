import SwiftUI

/// 圣诞氛围：全屏飘雪。挂在 GlassBackdrop 最上层（不拦截点击）。
///
/// 为什么不用 TimelineView(.animation)：iOS 26 的 SwiftUI 会把 TimelineView 的内容放到异步渲染线程
/// 求值（Apple FB24158327）。视图里被推断成 @MainActor 的闭包一旦在后台线程被调用，就会触发
/// MainActor 隔离断言（EXC_BREAKPOINT），表现为页面切换（例如点设置）时闪退。
/// 改为在主线程用 .task 定时推进一个 @State 时间戳，Canvas 在主线程重绘，完全不碰异步渲染线程。
///
/// - 每片雪花的参数（起点、大小、速度、摆幅、相位）由稳定 hash 决定，视图重建时不会跳；
/// - 「减弱动态效果」开启时只画静态的一层薄雪，不跑定时器；
/// - 纯 Canvas 绘制，几十片雪花只占一个绘制层。
struct SnowfallView: View {
    /// 雪花数量，按屏幕宽度自动算；iPad 更宽时多一些
    var density: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    /// 当前时间（秒）。每 40ms 由主线程 task 更新一次，驱动 Canvas 重绘
    @State private var now: TimeInterval = Date().timeIntervalSinceReferenceDate
    /// 飘雪速度倍率（设置页「主题模式」里调）
    @AppStorage(SnowfallPreference.speedKey) private var snowSpeed: Double = SnowfallPreference.defaultSpeed

    private struct Flake {
        let x0: Double        // 起始横坐标（0~1，相对宽度）
        let y0: Double        // 起始纵坐标（0~1，错开，避免整屏同时从顶部落下）
        let r: Double         // 半径（pt）
        let speed: Double     // 下落速度（屏幕高度 / 秒）
        let sway: Double      // 水平摆幅（相对宽度）
        let phase: Double     // 摆动相位
        let freq: Double      // 摆动频率
        let opacity: Double
        let rot: Double       // 初始旋转角
        let spin: Double      // 自转速度（弧度 / 秒，很小，像飘落时打转）
    }

    private func flake(_ i: Int) -> Flake {
        // 稳定 hash：同一个 i 永远得到同一组参数
        func h(_ seed: Int) -> Double {
            var x = UInt64(truncatingIfNeeded: i &* 73856093) &+ UInt64(truncatingIfNeeded: seed &* 19349663)
            x ^= x >> 13; x &*= 0x5bd1e9955bd1e995; x ^= x >> 15
            return Double(x % 10_000) / 10_000
        }
        return Flake(
            x0: h(1),
            y0: h(2),
            // 半径 1.6~5.2pt：小的就是圆点，大的画六角雪花晶体（≥2.6 带分枝）
            r: 1.6 + h(3) * 3.6,
            speed: 0.045 + h(4) * 0.075,
            sway: 0.008 + h(5) * 0.018,
            phase: h(6) * 2 * .pi,
            freq: 0.5 + h(7) * 0.9,
            opacity: 0.45 + h(8) * 0.5,
            rot: h(9) * .pi / 3,
            spin: (h(10) - 0.5) * 0.9
        )
    }

    /// 单位半径（1pt）的六角雪花：6 条主臂；大号再在两处各长一对 60° 小枝。
    /// 两种形态各建一次（static），画的时候用 GraphicsContext 平移/旋转/缩放复用 ——
    /// 之前是每帧、每片雪花都重建一次 18 段 Path，~80 片 × 30fps 把主线程压得掉帧。
    private static let unitFlakePlain = SnowfallView.unitSnowflake(withBranches: false)
    private static let unitFlakeBranched = SnowfallView.unitSnowflake(withBranches: true)
    private static let unitDot = Path(ellipseIn: CGRect(x: -0.6, y: -0.6, width: 1.2, height: 1.2))

    private static func unitSnowflake(withBranches: Bool) -> Path {
        var p = Path()
        for i in 0..<6 {
            let a = Double(i) * .pi / 3
            let dx = CGFloat(cos(a)), dy = CGFloat(sin(a))
            p.move(to: .zero)
            p.addLine(to: CGPoint(x: dx, y: dy))
            guard withBranches else { continue }
            for f in [CGFloat(0.55), CGFloat(0.82)] {
                let base = CGPoint(x: dx * f, y: dy * f)
                let bl = (1 - f) * 0.9
                for s in [-1.0, 1.0] {
                    let ba = a + s * Double.pi / 3
                    p.move(to: base)
                    p.addLine(to: CGPoint(x: base.x + CGFloat(cos(ba)) * bl, y: base.y + CGFloat(sin(ba)) * bl))
                }
            }
        }
        return p
    }

    /// flake 参数只按 count 生成一次（以前每帧 map 93 次、每次 10 个 hash）
    private static var flakeCache: [Int: [Flake]] = [:]
    private static func cachedFlakes(_ count: Int) -> [Flake] {
        if let c = flakeCache[count] { return c }
        let made = (0..<count).map { i -> Flake in
            func h(_ seed: Int) -> Double {
                var x = UInt64(truncatingIfNeeded: i &* 73856093) &+ UInt64(truncatingIfNeeded: seed &* 19349663)
                x ^= x >> 13; x &*= 0x5bd1e9955bd1e995; x ^= x >> 15
                return Double(x % 10_000) / 10_000
            }
            return Flake(
                x0: h(1), y0: h(2),
                r: 1.6 + h(3) * 3.6,
                speed: 0.045 + h(4) * 0.075,
                sway: 0.008 + h(5) * 0.018,
                phase: h(6) * 2 * .pi,
                freq: 0.5 + h(7) * 0.9,
                opacity: 0.45 + h(8) * 0.5,
                rot: h(9) * .pi / 3,
                spin: (h(10) - 0.5) * 0.9
            )
        }
        flakeCache[count] = made
        return made
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, hgt = geo.size.height
            // 数量：393pt 宽 ≈ 71 片（原来 93）。密度可调，上限 90
            let count = max(20, min(90, Int(Double(w) / 5.5 * density)))
            let flakes = Self.cachedFlakes(count)
            let snow = colorScheme == .dark ? Color.white : Color(red: 0.62, green: 0.70, blue: 0.86)
            let speed = min(3, max(0.2, snowSpeed))
            Canvas { ctx, _ in
                let t = reduceMotion ? 0 : now * speed
                for f in flakes {
                    let y: Double
                    let x: Double
                    if reduceMotion {
                        x = f.x0 * w
                        y = f.y0 * hgt
                    } else {
                        y = ((f.y0 + t * f.speed).truncatingRemainder(dividingBy: 1)) * (hgt + 20) - 10
                        x = (f.x0 + sin(t * f.freq + f.phase) * f.sway) * w
                    }
                    let rr = CGFloat(f.r)
                    let color = snow.opacity(reduceMotion ? f.opacity * 0.7 : f.opacity)

                    var c = ctx
                    c.translateBy(x: x, y: y)
                    if f.r < 2.1 {
                        // 小雪花：一个圆点（单位圆 × rr）
                        c.scaleBy(x: rr, y: rr)
                        c.fill(Self.unitDot, with: .color(color))
                    } else {
                        // 六角雪花晶体：单位路径 × rr，用 ctx 旋转/缩放复用，不再每帧新建 Path
                        if !reduceMotion { c.rotate(by: .radians(f.rot + t * f.spin)) }
                        c.scaleBy(x: rr, y: rr)
                        let unit = f.r >= 3.2 ? Self.unitFlakeBranched : Self.unitFlakePlain
                        // 线宽按缩放前换算：至少 0.7pt，否则 0.22×半径
                        c.stroke(unit, with: .color(color),
                                 style: StrokeStyle(lineWidth: max(0.7 / rr, 0.22), lineCap: .round))
                    }
                }
            }
        }
        .allowsHitTesting(false)   // 不拦截任何点击
        .accessibilityHidden(true) // 纯装饰，读屏不念
        .clipped()
        // 主线程定时推进：只在「减弱动态效果」关闭时跑；视图移出层级时 SwiftUI 自动取消
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 40_000_000)   // 25fps（原来 30fps）
                now = Date().timeIntervalSinceReferenceDate
            }
        }
    }
}

/// 圣诞飘雪开关（设置页「主题模式」里）
enum SnowfallPreference {
    static let key = "glass.snowfall.enabled"
    /// 飘雪速度倍率（0.3~2.5，默认 1.0）
    static let speedKey = "glass.snowfall.speed"
    static let defaultSpeed = 1.0
    /// 默认开启，与设置页 @AppStorage 的默认值保持一致。
    /// 注意：UserDefaults.bool(forKey:) 在键不存在时返回 false，会和设置页显示的「开」对不上，
    /// 所以这里用 object(forKey:) 判断「有没有写过」。
    static var isEnabled: Bool {
        (UserDefaults.standard.object(forKey: key) as? Bool) ?? true
    }
}
