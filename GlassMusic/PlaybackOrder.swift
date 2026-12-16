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
}
