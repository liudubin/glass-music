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
    /// 当前时间（秒）。每 1/30 秒由主线程 task 更新一次，驱动 Canvas 重绘
    @State private var now: TimeInterval = Date().timeIntervalSinceReferenceDate

    private struct Flake {
        let x0: Double        // 起始横坐标（0~1，相对宽度）
        let y0: Double        // 起始纵坐标（0~1，错开，避免整屏同时从顶部落下）
        let r: Double         // 半径（pt）
        let speed: Double     // 下落速度（屏幕高度 / 秒）
        let sway: Double      // 水平摆幅（相对宽度）
        let phase: Double     // 摆动相位
        let freq: Double      // 摆动频率
        let opacity: Double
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
            r: 1.4 + h(3) * 2.6,
            speed: 0.045 + h(4) * 0.075,
            sway: 0.008 + h(5) * 0.018,
            phase: h(6) * 2 * .pi,
            freq: 0.5 + h(7) * 0.9,
            opacity: 0.45 + h(8) * 0.5
        )
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, hgt = geo.size.height
            let count = max(24, min(110, Int(Double(w) / 4.2 * density)))
            let flakes = (0..<count).map(flake)
            let snow = colorScheme == .dark ? Color.white : Color(red: 0.62, green: 0.70, blue: 0.86)
            Canvas { ctx, _ in
                let t = reduceMotion ? 0 : now
                for f in flakes {
                    let y: Double
                    let x: Double
                    if reduceMotion {
                        // 减弱动态效果：静止的一层薄雪
                        x = f.x0 * w
                        y = f.y0 * hgt
                    } else {
                        // 下落：按时间取模，落到底部后回到顶部
                        y = ((f.y0 + t * f.speed).truncatingRemainder(dividingBy: 1)) * (hgt + 20) - 10
                        // 左右摆动
                        x = (f.x0 + sin(t * f.freq + f.phase) * f.sway) * w
                    }
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: x, y: y, width: f.r * 2, height: f.r * 2)),
                        with: .color(snow.opacity(reduceMotion ? f.opacity * 0.7 : f.opacity))
                    )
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
                try? await Task.sleep(nanoseconds: 33_000_000)
                now = Date().timeIntervalSinceReferenceDate
            }
        }
    }
}

/// 圣诞飘雪开关（设置页「主题模式」里）
enum SnowfallPreference {
    static let key = "glass.snowfall.enabled"
    /// 默认开启，与设置页 @AppStorage 的默认值保持一致。
    /// 注意：UserDefaults.bool(forKey:) 在键不存在时返回 false，会和设置页显示的「开」对不上，
    /// 所以这里用 object(forKey:) 判断「有没有写过」。
    static var isEnabled: Bool {
        (UserDefaults.standard.object(forKey: key) as? Bool) ?? true
    }
}
