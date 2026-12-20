import Foundation
import simd

final class TouchField {
    struct Finger {
        let slot: Int
        var position: SIMD2<Float>
        var velocity: SIMD2<Float> = .zero
        var contact: MultitouchContact
        var lastSeen: TimeInterval
        var touchBegan: TimeInterval
        var touchOrigin: SIMD2<Float>
        var travel: Float = 0
        var peakSize: Float

        var isTouching: Bool { contact.phase.isTouching }
    }

    struct Tap {
        let strength: Float
        let size: Float
    }

    static let tapMaximumDuration: TimeInterval = 0.28
    static let tapMaximumTravel: Float = 2.5
    static let settleDuration: TimeInterval = 3.5
    static let maximumFingers = Int(FieldMaximumFingers)
    static let maximumRipples = Int(FieldMaximumRipples)

    private static let palette: [SIMD3<Float>] = [
        SIMD3(0.36, 0.72, 1.00),
        SIMD3(1.00, 0.44, 0.74),
        SIMD3(1.00, 0.74, 0.34),
        SIMD3(0.44, 0.94, 0.66),
        SIMD3(0.70, 0.56, 1.00),
        SIMD3(1.00, 0.54, 0.44),
        SIMD3(0.48, 0.92, 0.95),
        SIMD3(0.95, 0.90, 0.48),
        SIMD3(0.84, 0.62, 1.00),
        SIMD3(0.64, 0.86, 0.48),
    ]

    private(set) var geometry: FieldGeometry
    private(set) var fingers: [Int32: Finger] = [:]
    private(set) var ripples: [Ripple] = []
    private(set) var lastTap: Tap?
    private var tapSizeRange: ClosedRange<Float> = 0.35...1.5
    private var settledAfter: TimeInterval = 0

    init(geometry: FieldGeometry) {
        self.geometry = geometry
    }

    var touchingCount: Int { fingers.values.count(where: \.isTouching) }
    var hoveringCount: Int { fingers.count - touchingCount }

    var primaryContact: MultitouchContact? {
        fingers.values.filter(\.isTouching).min { $0.touchBegan < $1.touchBegan }?.contact
    }

    func reset(geometry: FieldGeometry) {
        self.geometry = geometry
        fingers.removeAll()
        ripples.removeAll()
    }

    func keepAnimating(until time: TimeInterval) {
        settledAfter = max(settledAfter, time)
    }

    func isAnimating(at time: TimeInterval) -> Bool {
        time < settledAfter
    }

    func ingest(_ contacts: [MultitouchContact], at time: TimeInterval) {
        for contact in contacts {
            let position = contact.position * geometry.size
            if var finger = fingers[contact.identifier] {
                update(&finger, with: contact, at: position, time: time)
                fingers[contact.identifier] = finger
            } else {
                fingers[contact.identifier] = Finger(
                    slot: nextSlot(),
                    position: position,
                    contact: contact,
                    lastSeen: time,
                    touchBegan: time,
                    touchOrigin: position,
                    peakSize: contact.size
                )
            }
        }

        let present = Set(contacts.map(\.identifier))
        for (identifier, finger) in fingers where !present.contains(identifier) {
            if finger.isTouching { lift(finger, at: time) }
            fingers[identifier] = nil
        }
        keepAnimating(until: time + Self.settleDuration)
    }

    func encodeState(
        at time: TimeInterval,
        fingers fingerStates: inout [FingerState],
        ripples rippleStates: inout [RippleState]
    ) -> (fingerCount: Int, rippleCount: Int) {
        ripples.removeAll { !$0.isAlive(at: time) }
        if !fingers.isEmpty || !ripples.isEmpty {
            keepAnimating(until: time + Self.settleDuration)
        }

        let visibleFingers = fingers.values.prefix(Self.maximumFingers)
        for (index, finger) in visibleFingers.enumerated() {
            fingerStates[index] = FingerState(
                color: SIMD4(Self.color(forSlot: finger.slot), 1),
                position: finger.position,
                velocity: finger.velocity,
                size: finger.contact.size,
                isTouching: finger.isTouching ? 1 : 0
            )
        }
        for (index, ripple) in ripples.enumerated() {
            rippleStates[index] = RippleState(
                color: SIMD4(ripple.color, 1),
                center: ripple.center,
                radius: ripple.radius(at: time),
                amplitude: ripple.amplitude(at: time)
            )
        }
        return (visibleFingers.count, ripples.count)
    }

    private func update(
        _ finger: inout Finger,
        with contact: MultitouchContact,
        at position: SIMD2<Float>,
        time: TimeInterval
    ) {
        let elapsed = Float(time - finger.lastSeen)
        if elapsed > 0.001 {
            let measured = (position - finger.position) / elapsed
            finger.velocity += (measured - finger.velocity) * min(1, 40 * elapsed)
        }

        if contact.phase.isTouching && !finger.isTouching {
            finger.touchBegan = time
            finger.touchOrigin = position
            finger.travel = 0
            finger.peakSize = 0
        } else if finger.isTouching && !contact.phase.isTouching {
            lift(finger, at: time)
        }

        finger.position = position
        finger.contact = contact
        finger.lastSeen = time
        if finger.isTouching {
            finger.travel = max(finger.travel, simd_distance(position, finger.touchOrigin))
            finger.peakSize = max(finger.peakSize, contact.size)
        }
    }

    private func lift(_ finger: Finger, at time: TimeInterval) {
        guard time - finger.touchBegan < Self.tapMaximumDuration,
              finger.travel < Self.tapMaximumTravel,
              finger.peakSize > 0
        else { return }

        tapSizeRange = min(tapSizeRange.lowerBound, finger.peakSize)...max(tapSizeRange.upperBound, finger.peakSize)
        let strength = (finger.peakSize - tapSizeRange.lowerBound) / (tapSizeRange.upperBound - tapSizeRange.lowerBound)
        lastTap = Tap(strength: strength, size: finger.peakSize)

        if ripples.count == Self.maximumRipples {
            ripples.removeFirst()
        }
        ripples.append(
            Ripple(center: finger.touchOrigin, color: Self.color(forSlot: finger.slot), birth: time, strength: strength)
        )
    }

    private func nextSlot() -> Int {
        let usedSlots = Set(fingers.values.map(\.slot))
        var slot = 0
        while usedSlots.contains(slot) {
            slot += 1
        }
        return slot
    }

    private static func color(forSlot slot: Int) -> SIMD3<Float> {
        palette[slot % palette.count]
    }
}
