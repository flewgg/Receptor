import Accelerate
import AppKit
import Metal
import Testing
@testable import Receptor

@MainActor
struct FieldRendererTests {
    private static let viewportSize = CGSize(width: 600, height: 375)
    private static let pixelsPerPoint: CGFloat = 2

    private let field = TouchField(geometry: FieldGeometry(size: SIMD2(120, 75)))
    private let renderer: FieldRenderer
    private let target: MTLTexture

    init() throws {
        renderer = FieldRenderer(view: MetalLayerView(frame: .zero), field: field)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: FieldRenderer.pixelFormat,
            width: Int(Self.viewportSize.width * Self.pixelsPerPoint),
            height: Int(Self.viewportSize.height * Self.pixelsPerPoint),
            mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        target = try #require(renderer.device.makeTexture(descriptor: descriptor))
    }

    private func renderFrames(_ count: Int, from start: TimeInterval) throws {
        for frame in 0..<count {
            let commandBuffer = try #require(renderer.commandQueue.makeCommandBuffer())
            renderer.encodeFrame(
                into: commandBuffer,
                target: target,
                viewportSize: Self.viewportSize,
                pixelsPerPoint: Self.pixelsPerPoint,
                time: start + Double(frame) / 60
            )
            commandBuffer.commit()
            commandBuffer.waitUntilCompleted()
            #expect(commandBuffer.status == .completed)
        }
    }

    private func brightness(aroundNormalized point: SIMD2<Float>, radius: Int = 24) -> Float {
        let centerX = Int(point.x * Float(target.width))
        let centerY = Int((1 - point.y) * Float(target.height))
        let x = max(0, centerX - radius)..<min(target.width, centerX + radius)
        let y = max(0, centerY - radius)..<min(target.height, centerY + radius)
        let count = x.count * y.count * 4
        var halves = [UInt16](repeating: 0, count: count)
        halves.withUnsafeMutableBytes { raw in
            target.getBytes(
                raw.baseAddress!,
                bytesPerRow: x.count * 4 * MemoryLayout<UInt16>.size,
                from: MTLRegionMake2D(x.lowerBound, y.lowerBound, x.count, y.count),
                mipmapLevel: 0
            )
        }
        var floats = [Float](repeating: 0, count: count)
        halves.withUnsafeMutableBufferPointer { source in
            floats.withUnsafeMutableBufferPointer { destination in
                var sourceBuffer = vImage_Buffer(
                    data: source.baseAddress, height: 1, width: vImagePixelCount(count), rowBytes: count * 2
                )
                var destinationBuffer = vImage_Buffer(
                    data: destination.baseAddress, height: 1, width: vImagePixelCount(count), rowBytes: count * 4
                )
                let error = vImageConvert_Planar16FtoPlanarF(&sourceBuffer, &destinationBuffer, vImage_Flags(kvImageNoFlags))
                #expect(error == kvImageNoError)
            }
        }
        var total: Float = 0
        for index in stride(from: 0, to: count, by: 4) {
            total += floats[index] + floats[index + 1] + floats[index + 2]
        }
        return total
    }

    @Test func lightGathersUnderATouchingFinger() throws {
        let finger = SIMD2<Float>(0.3, 0.6)
        field.ingest([MultitouchContact(identifier: 1, phase: .touching, position: finger, size: 1)], at: 0)
        try renderFrames(30, from: 0)

        let underFinger = brightness(aroundNormalized: finger)
        let farAway = brightness(aroundNormalized: SIMD2(0.8, 0.2))
        #expect(underFinger > farAway * 3)
    }

    @Test func tapBrightensTheRestingGrid() throws {
        let tap = SIMD2<Float>(0.5, 0.5)
        try renderFrames(1, from: 0)
        #expect(brightness(aroundNormalized: tap) > 0)
        let resting = brightness(aroundNormalized: tap, radius: 60)

        field.ingest([MultitouchContact(identifier: 1, phase: .touching, position: tap, size: 1.4)], at: 0)
        field.ingest([], at: 0.05)
        try renderFrames(12, from: 0.05)

        let afterTap = brightness(aroundNormalized: tap, radius: 60)
        #expect(field.ripples.count == 1)
        #expect(afterTap > resting)
        #expect(afterTap > brightness(aroundNormalized: SIMD2(0.05, 0.9), radius: 60))
    }
}
