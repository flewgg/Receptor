import Foundation
import Testing
@testable import Receptor

@MainActor
struct ReadoutLabelTests {
    @Test func describesTheDeviceAndScale() {
        let text = ReadoutLabel.text(
            for: ReadoutLabel.Content(
                device: MultitouchDevice(id: 0, name: "Built-in Trackpad", isBuiltIn: true, surfaceSize: SIMD2(121.9, 74.1)),
                scale: 1,
                touchingCount: 0,
                hoveringCount: 0,
                inputRate: 0,
                frameRate: 0,
                primaryContact: nil,
                lastTap: nil,
                isLayoutRecognized: true
            )
        )
        #expect(text == "Built-in Trackpad  ·  122 × 74 mm  ·  1:1")
    }
}
