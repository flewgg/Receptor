import AppKit

final class PadWindowController: NSWindowController, NSWindowDelegate {
    private static let screenMargin: CGFloat = 24
    private static let bottomOffset: CGFloat = 28
    private static let readoutInterval: TimeInterval = 0.1

    let devices: [MultitouchDevice]
    private(set) var currentDevice: MultitouchDevice
    private let field: TouchField
    private let renderer: FieldRenderer
    private let materialView = NSVisualEffectView()
    private let metalView: MetalLayerView
    private let readoutLabel = ReadoutLabel()
    private var scale: CGFloat = 1
    private var inputRateMeter = RateMeter()
    private var isLayoutRecognized = true
    private var lastReadoutUpdate: TimeInterval = 0
    private var refitTimer: Timer?

    var showsReadout: Bool {
        get { !readoutLabel.isHidden }
        set {
            readoutLabel.isHidden = !newValue
            if newValue { updateReadout(force: true) }
        }
    }

    var contextMenu: NSMenu? {
        didSet {
            materialView.menu = contextMenu
            metalView.menu = contextMenu
        }
    }

    init(devices: [MultitouchDevice]) {
        self.devices = devices.isEmpty ? [.placeholder] : devices
        currentDevice = self.devices.first(where: \.isBuiltIn) ?? self.devices[0]
        field = TouchField(geometry: FieldGeometry(size: currentDevice.surfaceSize))
        let metalView = MetalLayerView(frame: .zero)
        self.metalView = metalView
        renderer = FieldRenderer(view: metalView, field: field)

        super.init(
            window: NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: 640, height: 400),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
        )
        configureWindow()
        configureContent()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        fit(on: NSScreen.main!, animated: false)
        window!.orderFrontRegardless()
    }

    func ingest(_ frame: MultitouchFrame) {
        if frame.deviceID != currentDevice.id,
           frame.contacts.contains(where: \.phase.isTouching),
           let device = devices.first(where: { $0.id == frame.deviceID }) {
            select(device)
        }
        guard frame.deviceID == currentDevice.id else { return }

        isLayoutRecognized = frame.isLayoutRecognized
        ingest(frame.contacts, at: frame.timestamp)
    }

    func ingest(_ contacts: [MultitouchContact], at timestamp: TimeInterval) {
        field.ingest(contacts, at: timestamp)
        if !contacts.isEmpty {
            inputRateMeter.record(timestamp)
        }
        renderer.wake()
        updateReadout(force: contacts.isEmpty)
    }

    func select(_ device: MultitouchDevice) {
        guard device != currentDevice else { return }
        currentDevice = device
        field.reset(geometry: FieldGeometry(size: device.surfaceSize))
        renderer.rebuildDots()
        inputRateMeter = RateMeter()
        fit(on: window!.screen!, animated: true)
    }

    private func configureWindow() {
        let window = window!
        window.title = String(localized: "Receptor")
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.delegate = self
    }

    private func configureContent() {
        materialView.material = .sidebar
        materialView.blendingMode = .behindWindow
        materialView.state = .active
        window!.contentView = materialView

        metalView.frame = materialView.bounds
        metalView.autoresizingMask = [.width, .height]
        metalView.metalLayer.masksToBounds = true
        metalView.metalLayer.cornerCurve = .continuous
        materialView.addSubview(metalView)

        materialView.addSubview(readoutLabel)
        NSLayoutConstraint.activate([
            readoutLabel.leadingAnchor.constraint(equalTo: materialView.leadingAnchor, constant: 14),
            readoutLabel.topAnchor.constraint(equalTo: materialView.topAnchor, constant: 10),
        ])
    }

    private func fit(on screen: NSScreen, animated: Bool) {
        let window = window!
        let density = screen.pointsPerMillimeter
        let surface = currentDevice.surfaceSize
        let naturalSize = CGSize(width: CGFloat(surface.x) * density, height: CGFloat(surface.y) * density)
        let visibleFrame = screen.visibleFrame
        let room = visibleFrame.insetBy(dx: Self.screenMargin, dy: Self.screenMargin).size
        scale = min(1, room.width / naturalSize.width, room.height / naturalSize.height)
        let size = CGSize(width: (naturalSize.width * scale).rounded(), height: (naturalSize.height * scale).rounded())

        var frame: CGRect
        if animated {
            frame = CGRect(
                x: window.frame.midX - size.width / 2,
                y: window.frame.midY - size.height / 2,
                width: size.width,
                height: size.height
            )
            frame.origin.x = min(max(frame.minX, visibleFrame.minX), visibleFrame.maxX - size.width)
            frame.origin.y = min(max(frame.minY, visibleFrame.minY), visibleFrame.maxY - size.height)
        } else {
            frame = CGRect(
                x: visibleFrame.midX - size.width / 2,
                y: visibleFrame.minY + Self.bottomOffset,
                width: size.width,
                height: size.height
            )
        }

        let cornerRadius = CGFloat(field.geometry.cornerRadius) * density * scale
        materialView.maskImage = Self.maskImage(cornerRadius: cornerRadius)
        metalView.metalLayer.cornerRadius = cornerRadius

        renderer.setMaximumFrameRate(screen.maximumFramesPerSecond)
        if animated {
            field.keepAnimating(until: ProcessInfo.processInfo.systemUptime + window.animationResizeTime(frame))
        }
        renderer.wake()
        window.setFrame(frame, display: true, animate: animated)
        window.invalidateShadow()
        updateReadout(force: true)
    }

    private func updateReadout(force: Bool = false) {
        guard showsReadout else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard force || now - lastReadoutUpdate >= Self.readoutInterval else { return }
        lastReadoutUpdate = now

        readoutLabel.update(
            with: ReadoutLabel.Content(
                device: currentDevice,
                scale: scale,
                touchingCount: field.touchingCount,
                hoveringCount: field.hoveringCount,
                inputRate: inputRateMeter.rate,
                frameRate: renderer.framesPerSecond,
                primaryContact: field.primaryContact,
                lastTap: field.lastTap,
                isLayoutRecognized: isLayoutRecognized
            )
        )
    }

    private static func maskImage(cornerRadius: CGFloat) -> NSImage {
        let continuousCornerExtent = (cornerRadius * 1.53).rounded(.up) + 1
        let side = 2 * continuousCornerExtent + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let shape = CALayer()
            shape.frame = rect
            shape.backgroundColor = .black
            shape.cornerRadius = cornerRadius
            shape.cornerCurve = .continuous
            shape.render(in: NSGraphicsContext.current!.cgContext)
            return true
        }
        image.capInsets = NSEdgeInsets(
            top: continuousCornerExtent,
            left: continuousCornerExtent,
            bottom: continuousCornerExtent,
            right: continuousCornerExtent
        )
        image.resizingMode = .stretch
        return image
    }

    func windowDidChangeScreen(_ notification: Notification) {
        refitTimer?.invalidate()
        refitTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, NSEvent.pressedMouseButtons == 0 else { return }
                self.refitTimer?.invalidate()
                self.fit(on: self.window!.screen!, animated: true)
            }
        }
    }

    func windowDidChangeBackingProperties(_ notification: Notification) {
        renderer.wake()
    }
}
