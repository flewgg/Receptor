import Foundation

nonisolated struct Ripple: Sendable {
    let center: SIMD2<Float>
    let color: SIMD3<Float>
    let birth: TimeInterval
    let strength: Float

    var lifetime: TimeInterval { 0.45 + 0.5 * Double(strength) }
    var reach: Float { 12 + 68 * strength }

    func isAlive(at time: TimeInterval) -> Bool {
        time - birth <= lifetime
    }

    func radius(at time: TimeInterval) -> Float {
        let remaining = 1 - progress(at: time)
        return 2 + (reach - 2) * (1 - remaining * remaining)
    }

    func amplitude(at time: TimeInterval) -> Float {
        let remaining = 1 - progress(at: time)
        return (0.35 + 0.65 * strength) * remaining * remaining
    }

    private func progress(at time: TimeInterval) -> Float {
        Float((time - birth) / lifetime)
    }
}
