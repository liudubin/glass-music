import Foundation

/// Accumulates only active animation time, so resuming never skips ahead.
struct AnimationClock: Equatable {
    private var accumulated: TimeInterval = 0
    private var startedAt: Date?

    func elapsed(at date: Date) -> TimeInterval {
        accumulated + (startedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }

    mutating func setRunning(_ running: Bool, at date: Date) {
        if running {
            if startedAt == nil { startedAt = date }
        } else if startedAt != nil {
            accumulated = elapsed(at: date)
            startedAt = nil
        }
    }
}
