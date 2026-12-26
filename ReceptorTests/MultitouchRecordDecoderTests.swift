import Foundation
import Testing
@testable import Receptor

struct MultitouchRecordDecoderTests {
    private struct Record {
        var identifier: Int32 = 7
        var state: Int32 = 4
        var position = SIMD2<Float>(0.25, 0.75)
        var size: Float = 0.9
        var angle: Float = 0.5
        var majorAxis: Float = 9.25
        var minorAxis: Float = 7.5
    }

    private func bytes(for records: [Record]) -> [UInt8] {
        // Keep the known device layout independent of the decoder being tested.
        let recordStride = 96
        var buffer = [UInt8](repeating: 0, count: records.count * recordStride)
        buffer.withUnsafeMutableBytes { raw in
            for (index, record) in records.enumerated() {
                let base = index * recordStride
                raw.storeBytes(of: record.identifier, toByteOffset: base + 16, as: Int32.self)
                raw.storeBytes(of: record.state, toByteOffset: base + 20, as: Int32.self)
                raw.storeBytes(of: record.position.x, toByteOffset: base + 32, as: Float.self)
                raw.storeBytes(of: record.position.y, toByteOffset: base + 36, as: Float.self)
                raw.storeBytes(of: record.size, toByteOffset: base + 48, as: Float.self)
                raw.storeBytes(of: record.angle, toByteOffset: base + 56, as: Float.self)
                raw.storeBytes(of: record.majorAxis, toByteOffset: base + 60, as: Float.self)
                raw.storeBytes(of: record.minorAxis, toByteOffset: base + 64, as: Float.self)
            }
        }
        return buffer
    }

    private func decode(_ records: [Record]) -> MultitouchRecordDecoder.Result {
        bytes(for: records).withUnsafeBytes(MultitouchRecordDecoder.decode)
    }

    @Test func decodesEveryField() throws {
        let result = decode([Record()])
        let contact = try #require(result.contacts.first)

        #expect(result.isLayoutRecognized)
        #expect(contact.identifier == 7)
        #expect(contact.phase == .touching)
        #expect(contact.position == SIMD2(0.25, 0.75))
        #expect(contact.size == 0.9)
        #expect(contact.angle == 0.5)
        #expect(contact.majorAxis == 9.25)
        #expect(contact.minorAxis == 7.5)
    }

    @Test(arguments: [
        (Int32(1), MultitouchContact.Phase.startingInRange),
        (2, .hovering),
        (3, .makingContact),
        (4, .touching),
        (5, .breakingContact),
        (6, .lingeringInRange),
    ])
    func keepsTouchingAndHoveringPhases(state: Int32, phase: MultitouchContact.Phase) throws {
        let contact = try #require(decode([Record(state: state)]).contacts.first)
        #expect(contact.phase == phase)
    }

    @Test(arguments: [Int32(0), 7])
    func dropsContactsThatAreNotNearTheSurface(state: Int32) {
        let result = decode([Record(state: state)])
        #expect(result.contacts.isEmpty)
        #expect(result.isLayoutRecognized)
    }

    @Test func flagsRecordsThatDoNotMatchTheKnownLayout() {
        let result = decode([Record(), Record(state: 42), Record(position: SIMD2(.nan, 0.5))])
        #expect(result.contacts.count == 1)
        #expect(!result.isLayoutRecognized)
    }

    @Test func decodesSeveralRecordsInOrder() {
        let result = decode([Record(identifier: 1), Record(identifier: 2), Record(identifier: 3)])
        #expect(result.contacts.map(\.identifier) == [1, 2, 3])
    }
}
