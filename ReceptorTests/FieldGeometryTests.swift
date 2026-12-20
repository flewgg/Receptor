import Foundation
import Testing
@testable import Receptor

struct FieldGeometryTests {
    @Test func placesDotsOnAGridInsideThePad() {
        let geometry = FieldGeometry(size: SIMD2(120, 75))
        let positions = geometry.restPositions()

        #expect(!positions.isEmpty)
        #expect(positions.count <= 40 * 25)
        for position in positions {
            #expect(position.x > 0 && position.x < 120)
            #expect(position.y > 0 && position.y < 75)
            #expect(geometry.contains(position))
        }
    }

    @Test func leavesTheRoundedCornersEmpty() {
        let geometry = FieldGeometry(size: SIMD2(120, 75))
        #expect(!geometry.contains(SIMD2(0.1, 0.1)))
        #expect(geometry.contains(SIMD2(60, 37.5)))
    }

    @Test func scalesTheCornerRadiusWithTheShortSide() {
        #expect(FieldGeometry(size: SIMD2(160, 100)).cornerRadius == 100 * FieldGeometry.cornerRadiusRatio)
        #expect(FieldGeometry(size: SIMD2(50, 90)).cornerRadius == 50 * FieldGeometry.cornerRadiusRatio)
    }
}
