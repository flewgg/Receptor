import simd

nonisolated struct FieldGeometry: Sendable {
    static let dotSpacing: Float = 3
    static let cornerRadiusRatio: Float = 0.065

    let size: SIMD2<Float>

    var cornerRadius: Float { min(size.x, size.y) * Self.cornerRadiusRatio }

    func restPositions() -> [SIMD2<Float>] {
        let columns = Int(size.x / Self.dotSpacing)
        let rows = Int(size.y / Self.dotSpacing)
        let step = size / SIMD2(Float(columns), Float(rows))

        return (0..<rows).flatMap { row in
            (0..<columns).map { column in (SIMD2(Float(column), Float(row)) + 0.5) * step }
        }
        .filter { contains($0, inset: 0.8) }
    }

    func contains(_ point: SIMD2<Float>, inset: Float = 0) -> Bool {
        let nearest = simd_clamp(point, SIMD2(repeating: cornerRadius), size - cornerRadius)
        return simd_distance(point, nearest) <= max(cornerRadius - inset, 0)
    }
}
