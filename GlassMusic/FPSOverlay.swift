import SwiftUI
import QuartzCore
import UIKit

/// DEBUG 构建专用：实时帧率浮层（CADisplayLink 计数），用于在真机上验证 ProMotion 120Hz。
final class FPSMonitor: ObservableObject {
    @Published private(set) var fps: Int = 0
    @Published private(set) var maxFPS: Int = UIScreen.main.maximumFramesPerSecond

    private var link: CADisplayLink?
    private var frames = 0
    private var lastSample = CACurrentMediaTime()

    func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
        lastSample = CACurrentMediaTime()
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick() {
        frames += 1
        let now = CACurrentMediaTime()
        let elapsed = now - lastSample
        if elapsed >= 0.5 {
            fps = Int((Double(frames) / elapsed).rounded())
            frames = 0
            lastSample = now
        }
    }
}

/// 帧率浮层入口：Release 构建恒为空，DEBUG 构建按「我的 → 设置 → 显示帧率浮层」显示。
struct DebugFPSOverlay: View {
    @AppStorage("glass.debugFPS") private var enabled = false

    var body: some View {
        #if DEBUG
        if enabled {
            FPSOverlay()
        }
        #else
        EmptyView()
        #endif
    }
}

private struct FPSOverlay: View {
    @StateObject private var monitor = FPSMonitor()

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text("\(monitor.fps) Hz")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
            Text("max \(monitor.maxFPS)")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.black.opacity(0.55), in: Capsule())
        .onAppear { monitor.start() }
        .onDisappear { monitor.stop() }
        .allowsHitTesting(false)
        .accessibilityIdentifier("fps-overlay")
    }

    private var color: Color {
        if monitor.maxFPS < 110 { return .yellow }   // 设备本身不支持 120Hz
        return monitor.fps >= 110 ? .green : (monitor.fps >= 55 ? .yellow : .red)
    }
}
