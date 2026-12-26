import Foundation
import Testing
@testable import Receptor

@MainActor
struct TouchFieldTests {
    private let field = TouchField(geometry: FieldGeometry(size: SIMD2(120, 75)))

    private func contact(
        _ identifier: Int32,
        _ phase: MultitouchContact.Phase = .touching,
        at position: SIMD2<Float> = SIMD2(0.5, 0.5),
        size: Float = 1
    ) -> MultitouchContact {
        MultitouchContact(identifier: identifier, phase: phase, position: position, size: size)
    }

    private func encode(at time: TimeInterval) -> (fingers: [FingerState], ripples: [RippleState]) {
        var fingers = [FingerState](repeating: FingerState(), count: TouchField.maximumFingers)
        var ripples = [RippleState](repeating: RippleState(), count: TouchField.maximumRipples)
        let counts = field.encodeState(at: time, fingers: &fingers, ripples: &ripples)
        return (Array(fingers.prefix(counts.fingerCount)), Array(ripples.prefix(counts.rippleCount)))
    }

    @Test func mapsNormalizedPositionsToMillimeters() throws {
        field.ingest([contact(1, at: SIMD2(0.25, 0.5))], at: 0)
        let finger = try #require(encode(at: 0).fingers.first)
        #expect(finger.position == SIMD2(30, 37.5))
        #expect(finger.isTouching == 1)
    }

    @Test func countsTouchingAndHoveringFingersSeparately() {
        field.ingest([contact(1), contact(2, .hovering), contact(3, .lingeringInRange)], at: 0)
        #expect(field.touchingCount == 1)
        #expect(field.hoveringCount == 2)
    }

    @Test func aQuickStillTapStartsARipple() {
        field.ingest([contact(1, size: 1.2)], at: 0)
        field.ingest([], at: 0.1)

        #expect(field.fingers.isEmpty)
        #expect(field.ripples.count == 1)
        #expect(field.lastTap != nil)
        #expect(encode(at: 0.15).ripples.count == 1)
    }

    @Test func aLongPressDoesNotRipple() {
        field.ingest([contact(1)], at: 0)
        field.ingest([], at: TouchField.tapMaximumDuration + 0.1)
        #expect(field.ripples.isEmpty)
    }

    @Test func aSlideDoesNotRipple() {
        field.ingest([contact(1, at: SIMD2(0.1, 0.5))], at: 0)
        field.ingest([contact(1, at: SIMD2(0.4, 0.5))], at: 0.05)
        field.ingest([], at: 0.1)
        #expect(field.ripples.isEmpty)
    }

    @Test func firmerTapsMakeStrongerRipples() throws {
        field.ingest([contact(1, size: 0.4)], at: 0)
        field.ingest([], at: 0.05)
        field.ingest([contact(2, size: 1.6)], at: 1)
        field.ingest([], at: 1.05)

        let strengths = field.ripples.map(\.strength)
        try #require(strengths.count == 2)
        #expect(strengths[0] < strengths[1])
    }

    @Test func ripplesExpireAfterTheirLifetime() throws {
        field.ingest([contact(1)], at: 0)
        field.ingest([], at: 0.05)
        let ripple = try #require(field.ripples.first)
        #expect(encode(at: 0.05 + ripple.lifetime + 0.01).ripples.isEmpty)
    }

    @Test func keepsAnimatingUntilTheFieldHasSettled() {
        field.ingest([contact(1, at: SIMD2(0.1, 0.5))], at: 0)
        field.ingest([contact(1, at: SIMD2(0.4, 0.5))], at: 0.5)
        field.ingest([], at: 1)

        #expect(field.isAnimating(at: 1 + TouchField.settleDuration - 0.01))
        #expect(!field.isAnimating(at: 1 + TouchField.settleDuration + 0.01))
    }

    @Test func givesEachFingerItsOwnColor() {
        field.ingest([contact(1), contact(2), contact(3)], at: 0)
        let colors = Set(encode(at: 0).fingers.map(\.color))
        #expect(colors.count == 3)
    }

    @Test func neverEncodesMoreFingersThanTheShaderAccepts() {
        let contacts = (0..<40).map { contact(Int32($0)) }
        field.ingest(contacts, at: 0)
        #expect(encode(at: 0).fingers.count == TouchField.maximumFingers)
    }
}
