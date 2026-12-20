import AppKit
import Metal
import QuartzCore

final class FieldRenderer: NSObject {
    static let pixelFormat: MTLPixelFormat = .rgba16Float

    let field: TouchField
    let device: MTLDevice
    let commandQueue: MTLCommandQueue

    private let view: MetalLayerView
    private let displayLink: CAMetalDisplayLink
    private let updatePipeline: MTLComputePipelineState
    private let renderPipeline: MTLRenderPipelineState
    private let renderPassDescriptor = MTLRenderPassDescriptor()
    private var dotBuffer: MTLBuffer
    private var dotCount: Int
    private var fingerStates = [FingerState](repeating: FingerState(), count: TouchField.maximumFingers)
    private var rippleStates = [RippleState](repeating: RippleState(), count: TouchField.maximumRipples)
    private var lastFrameTime: TimeInterval?
    private var frameRateMeter = RateMeter()

    var framesPerSecond: Int { frameRateMeter.rate }

    init(view: MetalLayerView, field: TouchField) {
        let device = MTLCreateSystemDefaultDevice()!
        let library = device.makeDefaultLibrary()!
        let commandQueue = device.makeCommandQueue()!

        self.view = view
        self.field = field
        self.device = device
        self.commandQueue = commandQueue
        updatePipeline = try! device.makeComputePipelineState(function: library.makeFunction(name: "updateDots")!)
        renderPipeline = try! device.makeRenderPipelineState(descriptor: Self.renderPipelineDescriptor(library: library))
        (dotBuffer, dotCount) = Self.makeDots(for: field.geometry, device: device, commandQueue: commandQueue)
        displayLink = CAMetalDisplayLink(metalLayer: view.metalLayer)
        super.init()

        view.metalLayer.device = device
        view.metalLayer.pixelFormat = Self.pixelFormat
        view.metalLayer.colorspace = CGColorSpace(name: CGColorSpace.extendedSRGB)
        view.metalLayer.wantsExtendedDynamicRangeContent = true
        view.metalLayer.isOpaque = false

        renderPassDescriptor.colorAttachments[0].loadAction = .clear
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        displayLink.delegate = self
        displayLink.preferredFrameLatency = 1
        displayLink.isPaused = true
    }

    func rebuildDots() {
        (dotBuffer, dotCount) = Self.makeDots(for: field.geometry, device: device, commandQueue: commandQueue)
        lastFrameTime = nil
    }

    func setMaximumFrameRate(_ framesPerSecond: Int) {
        let rate = Float(framesPerSecond)
        displayLink.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: rate, preferred: rate)
    }

    func wake() {
        guard displayLink.isPaused else { return }
        displayLink.isPaused = false
        displayLink.add(to: .main, forMode: .common)
    }

    func encodeFrame(
        into commandBuffer: MTLCommandBuffer,
        target: MTLTexture,
        viewportSize: CGSize,
        pixelsPerPoint: CGFloat,
        time: TimeInterval
    ) {
        let deltaTime = Float(min(time - (lastFrameTime ?? time), 1.0 / 30))
        lastFrameTime = time

        let counts = field.encodeState(at: time, fingers: &fingerStates, ripples: &rippleStates)
        var uniforms = FieldUniforms(
            viewportSize: SIMD2(Float(viewportSize.width), Float(viewportSize.height)),
            pixelsPerPoint: Float(pixelsPerPoint),
            pointsPerMillimeter: Float(viewportSize.width) / field.geometry.size.x,
            deltaTime: deltaTime,
            riseRate: 1 - exp(-deltaTime / 0.04),
            fallRate: 1 - exp(-deltaTime / 0.55),
            substeps: UInt32(max(1, (deltaTime * 240).rounded(.up))),
            fingerCount: UInt32(counts.fingerCount),
            rippleCount: UInt32(counts.rippleCount)
        )

        let compute = commandBuffer.makeComputeCommandEncoder()!
        compute.label = "Update Dots"
        compute.setComputePipelineState(updatePipeline)
        compute.setBuffer(dotBuffer, offset: 0, index: Int(BufferIndexDots.rawValue))
        compute.setBytes(&uniforms, length: MemoryLayout<FieldUniforms>.stride, index: Int(BufferIndexUniforms.rawValue))
        compute.setBytes(fingerStates, length: MemoryLayout<FingerState>.stride * fingerStates.count, index: Int(BufferIndexFingers.rawValue))
        compute.setBytes(rippleStates, length: MemoryLayout<RippleState>.stride * rippleStates.count, index: Int(BufferIndexRipples.rawValue))
        compute.dispatchThreads(
            MTLSize(width: dotCount, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: updatePipeline.threadExecutionWidth, height: 1, depth: 1)
        )
        compute.endEncoding()

        renderPassDescriptor.colorAttachments[0].texture = target
        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder.label = "Draw Dots"
        encoder.setRenderPipelineState(renderPipeline)
        encoder.setVertexBuffer(dotBuffer, offset: 0, index: Int(BufferIndexDots.rawValue))
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<FieldUniforms>.stride, index: Int(BufferIndexUniforms.rawValue))
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: dotCount)
        encoder.endEncoding()
        renderPassDescriptor.colorAttachments[0].texture = nil
    }

    private func render(_ drawable: CAMetalDrawable) {
        let now = ProcessInfo.processInfo.systemUptime
        frameRateMeter.record(now)

        let commandBuffer = commandQueue.makeCommandBuffer()!
        encodeFrame(
            into: commandBuffer,
            target: drawable.texture,
            viewportSize: view.bounds.size,
            pixelsPerPoint: view.metalLayer.contentsScale,
            time: now
        )
        commandBuffer.present(drawable)
        commandBuffer.commit()

        if !field.isAnimating(at: now) {
            displayLink.isPaused = true
            displayLink.remove(from: .main, forMode: .common)
            lastFrameTime = nil
        }
    }

    private static func makeDots(
        for geometry: FieldGeometry,
        device: MTLDevice,
        commandQueue: MTLCommandQueue
    ) -> (MTLBuffer, Int) {
        let dots = geometry.restPositions().map { Dot(rest: $0, offset: .zero, velocity: .zero, heat: .zero) }
        let length = MemoryLayout<Dot>.stride * dots.count
        let staging = device.makeBuffer(bytes: dots, length: length, options: .storageModeShared)!
        let buffer = device.makeBuffer(length: length, options: .storageModePrivate)!
        buffer.label = "Dots"

        let commandBuffer = commandQueue.makeCommandBuffer()!
        let blit = commandBuffer.makeBlitCommandEncoder()!
        blit.copy(from: staging, sourceOffset: 0, to: buffer, destinationOffset: 0, size: length)
        blit.endEncoding()
        commandBuffer.commit()
        return (buffer, dots.count)
    }

    private static func renderPipelineDescriptor(library: MTLLibrary) -> MTLRenderPipelineDescriptor {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Dots"
        descriptor.vertexFunction = library.makeFunction(name: "dotVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "dotFragment")

        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = pixelFormat
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = .one
        attachment.destinationRGBBlendFactor = .one
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        return descriptor
    }
}

extension FieldRenderer: @preconcurrency CAMetalDisplayLinkDelegate {
    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        render(update.drawable)
    }
}
