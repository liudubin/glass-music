import SwiftUI

/// A local timeline: only its animated subtree redraws on each frame.
struct PlayerAnimationTimeline<Content: View>: View {
    let isPlaying: Bool
    var minimumInterval: Double? = nil
    @ViewBuilder let content: (TimeInterval) -> Content

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clock = AnimationClock()
    @State private var isVisible = false

    private var isRunning: Bool {
        isVisible && isPlaying && scenePhase == .active && !reduceMotion
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: minimumInterval, paused: !isRunning)) { timeline in
            content(clock.elapsed(at: timeline.date))
        }
        .onAppear {
            isVisible = true
            clock.setRunning(isRunning, at: Date())
        }
        .onChange(of: isRunning) { running in
            clock.setRunning(running, at: Date())
        }
        .onDisappear {
            clock.setRunning(false, at: Date())
            isVisible = false
        }
    }
}
