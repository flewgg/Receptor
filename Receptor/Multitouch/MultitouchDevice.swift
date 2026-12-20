import Foundation

nonisolated struct MultitouchDevice: Equatable, Sendable {
    let id: Int
    let name: String
    let isBuiltIn: Bool
    let surfaceSize: SIMD2<Float>

    static let placeholder = MultitouchDevice(
        id: 0,
        name: String(localized: "No Multitouch Device"),
        isBuiltIn: false,
        surfaceSize: SIMD2(160, 100)
    )
}
