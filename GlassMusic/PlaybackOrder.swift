import Foundation

/// Pure queue-order helpers so shuffle cycling and queue removal can be unit tested
/// without an AVPlayer. `PlayerManager` owns the mutable `playOrder` / `orderPosition`.
enum PlaybackOrder {
    /// Keep the current song at the cursor when entering shuffle or rebuilding a queue.
    static func shuffled(count: Int, currentIndex: Int) -> [Int] {
        guard count > 0 else { return [] }
        var remaining = Array(0..<count)
        guard remaining.indices.contains(currentIndex) else { return remaining.shuffled() }
        remaining.remove(at: currentIndex)
        remaining.shuffle()
        return [currentIndex] + remaining
    }

    /// Next queue index (and next order position) for `advance()`.
    /// Manual next in repeat-one calls this too: only natural track end restarts the
    /// current song, which `PlayerManager` handles in its end observer.
    static func nextStep(
        currentIndex: Int,
        count: Int,
        playMode: PlayMode,
        playOrder: [Int],
        orderPosition: Int
    ) -> (index: Int, orderPosition: Int)? {
        guard count > 0 else { return nil }
        switch playMode {
        case .shuffle:
            guard !playOrder.isEmpty else { return nil }
            let position = normalizedPosition(orderPosition, count: playOrder.count)
            let nextPosition = (position + 1) % playOrder.count
            let index = playOrder[nextPosition]
            guard (0..<count).contains(index) else { return nil }
            return (index: index, orderPosition: nextPosition)
        case .sequential, .repeatOne:
            let current = min(max(currentIndex, 0), count - 1)
            let index = (current + 1) % count
            return (index: index, orderPosition: index)
        }
    }

    /// Previous position in shuffle order, wrapping; nil when the order is empty.
    static func previousPosition(before position: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        let normalized = normalizedPosition(position, count: count)
        return (normalized - 1 + count) % count
    }

    /// New current index after removing `queue[removedIndex]`; nil if the queue becomes empty.
    static func currentIndexAfterRemoving(index removedIndex: Int, currentIndex: Int, remainingCount: Int) -> Int? {
        guard remainingCount > 0 else { return nil }
        if removedIndex < currentIndex {
            return currentIndex - 1
        }
        return min(max(currentIndex, 0), remainingCount - 1)
    }

    private static func normalizedPosition(_ position: Int, count: Int) -> Int {
        let remainder = position % count
        return remainder >= 0 ? remainder : remainder + count
    }
}
