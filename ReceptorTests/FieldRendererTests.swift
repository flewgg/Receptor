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

    private func pixels() -> [Float] {
        let count = target.width * target.height * 4
        var halves = [UInt16](repeating: 0, count: count)
        halves.withUnsafeMutableBytes { raw in
            target.getBytes(
                raw.baseAddress!,
                bytesPerRow: target.width * 4 * MemoryLayout<UInt16>.size,
                from: MTLRegionMake2D(0, 0, target.width, target.height),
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
                vImageConvert_Planar16FtoPlanarF(&sourceBuffer, &destinationBuffer, vImage_Flags(kvImageNoFlags))
            }
        }
        return floats
    }

    private func brightness(_ pixels: [Float], aroundNormalized point: SIMD2<Float>, radius: Int = 24) -> Float {
        let centerX = Int(point.x * Float(target.width))
        let centerY = Int((1 - point.y) * Float(target.height))
        var total: Float = 0
        for y in max(0, centerY - radius)..<min(target.height, centerY + radius) {
            for x in max(0, centerX - radius)..<min(target.width, centerX + radius) {
                let index = (y * target.width + x) * 4
                total += pixels[index] + pixels[index + 1] + pixels[index + 2]
            }
        }
        return total
    }

    private func pngData(_ pixels: [Float]) -> Data? {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: target.width,
            pixelsHigh: target.height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: target.width * 4,
            bitsPerPixel: 32
        )
        guard let bitmap, let data = bitmap.bitmapData else { return nil }
        for index in 0..<(target.width * target.height) {
            let alpha = min(max(pixels[index * 4 + 3], 0), 1)
            for channel in 0..<3 {
                let light = min(max(pixels[index * 4 + channel], 0), 1)
                let background: Float = 0.08 * (1 - alpha)
                data[index * 4 + channel] = UInt8(min(light + background, 1) * 255)
            }
            data[index * 4 + 3] = 255
        }
        return bitmap.representation(using: .png, properties: [:])
    }

    @Test func drawsTheRestingGridWithoutInput() throws {
        try renderFrames(1, from: 0)
        let image = pixels()
        #expect(brightness(image, aroundNormalized: SIMD2(0.5, 0.5)) > 0)
    }

    @Test func lightGathersUnderATouchingFinger() throws {
        let finger = SIMD2<Float>(0.3, 0.6)
        for frame in 0..<30 {
            field.ingest(
                [MultitouchContact(identifier: 1, phase: .touching, position: finger, size: 1)],
                at: Double(frame) / 60
            )
        }
        try renderFrames(30, from: 0)

        let image = pixels()
        let underFinger = brightness(image, aroundNormalized: finger)
        let farAway = brightness(image, aroundNormalized: SIMD2(0.8, 0.2))
        #expect(underFinger > farAway * 3)

        if let png = pngData(image) {
            Attachment.record(png, named: "touching-finger.png")
        }
    }

    @Test func ripplesLightTheFieldAfterATap() throws {
        let tap = SIMD2<Float>(0.5, 0.5)
        field.ingest([MultitouchContact(identifier: 1, phase: .touching, position: tap, size: 1.4)], at: 0)
        field.ingest([], at: 0.05)
        try renderFrames(12, from: 0.05)

        let image = pixels()
        #expect(field.ripples.count == 1)
        #expect(brightness(image, aroundNormalized: tap, radius: 60) > brightness(image, aroundNormalized: SIMD2(0.05, 0.9), radius: 60))

        if let png = pngData(image) {
            Attachment.record(png, named: "tap-ripple.png")
        }
    }
}
