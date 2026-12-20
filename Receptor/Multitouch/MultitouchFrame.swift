import Foundation

nonisolated struct MultitouchFrame: Sendable {
    let deviceID: Int
    let timestamp: TimeInterval
    let contacts: [MultitouchContact]
    let isLayoutRecognized: Bool
}
