import Foundation

final class DemoDriver {
    private static let frameInterval: TimeInterval = 1.0 / 120

    private let deliver: ([MultitouchContact], TimeInterval) -> Void
    private var timer: Timer?
    private var startTime: TimeInterval = 0

    var isRunning: Bool { timer != nil }

    init(deliver: @escaping ([MultitouchContact], TimeInterval) -> Void) {
        self.deliver = deliver
    }

    func start() {
        startTime = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: Self.frameInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        deliver([], ProcessInfo.processInfo.systemUptime)
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        deliver(Self.contacts(at: now - startTime), now)
    }

    static func contacts(at elapsed: TimeInterval) -> [MultitouchContact] {
        let angle = Float(elapsed * 1.7)
        var contacts = [
            MultitouchContact(
                identifier: 1,
                phase: .touching,
                position: SIMD2(0.62 + 0.2 * cos(angle), 0.58 + 0.25 * sin(angle)),
                size: 1
            ),
        ]

        let beatLength = 1.2
        let beat = Int(elapsed / beatLength)
        if elapsed - Double(beat) * beatLength < 0.1 {
            let spots: [SIMD2<Float>] = [SIMD2(0.2, 0.3), SIMD2(0.35, 0.7), SIMD2(0.8, 0.25)]
            let sizes: [Float] = [0.4, 0.9, 1.6]
            contacts.append(
                MultitouchContact(
                    identifier: Int32(100 + beat),
                    phase: .touching,
                    position: spots[beat % spots.count],
                    size: sizes[beat % sizes.count]
                )
            )
        }
        return contacts
    }
}
