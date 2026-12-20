import Foundation

nonisolated struct RateMeter: Sendable {
    private(set) var rate = 0
    private var windowStart: TimeInterval = 0
    private var count = 0

    mutating func record(_ time: TimeInterval) {
        let elapsed = time - windowStart
        if elapsed >= 1 {
            rate = elapsed < 2 ? Int((Double(count) / elapsed).rounded()) : 0
            windowStart = time
            count = 0
        }
        count += 1
    }
}
