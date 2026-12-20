import Foundation

nonisolated struct MultitouchContact: Sendable {
    enum Phase: Int32, Sendable {
        case notTracking = 0
        case startingInRange = 1
        case hovering = 2
        case makingContact = 3
        case touching = 4
        case breakingContact = 5
        case lingeringInRange = 6
        case outOfRange = 7

        var isTouching: Bool {
            switch self {
            case .makingContact, .touching, .breakingContact: true
            default: false
            }
        }

        var isHovering: Bool {
            switch self {
            case .startingInRange, .hovering, .lingeringInRange: true
            default: false
            }
        }
    }

    var identifier: Int32
    var phase: Phase
    var position: SIMD2<Float>
    var size: Float
    var angle: Float = 0
    var majorAxis: Float = 0
    var minorAxis: Float = 0
}
