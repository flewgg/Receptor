import AppKit

final class ReadoutLabel: NSTextField {
    struct Content {
        var device: MultitouchDevice
        var scale: CGFloat
        var touchingCount: Int
        var hoveringCount: Int
        var inputRate: Int
        var frameRate: Int
        var primaryContact: MultitouchContact?
        var lastTap: TouchField.Tap?
        var isLayoutRecognized: Bool
    }

    convenience init() {
        self.init(labelWithString: "")
        font = .monospacedSystemFont(ofSize: 10, weight: .medium)
        textColor = NSColor(white: 1, alpha: 0.42)
        maximumNumberOfLines = 4
        translatesAutoresizingMaskIntoConstraints = false
    }

    func update(with content: Content) {
        let text = Self.text(for: content)
        if text != stringValue {
            stringValue = text
        }
    }

    static func text(for content: Content) -> String {
        let size = content.device.surfaceSize
        let scale = content.scale == 1
            ? "1:1"
            : Double(content.scale).formatted(.percent.precision(.fractionLength(0)))
        var lines = [
            "\(content.device.name)  ·  \(Int(size.x.rounded())) × \(Int(size.y.rounded())) mm  ·  \(scale)"
        ]

        if content.touchingCount + content.hoveringCount > 0 {
            var activity = ["\(content.touchingCount) touching"]
            if content.hoveringCount > 0 { activity.append("\(content.hoveringCount) hovering") }
            activity.append("\(content.inputRate) Hz in")
            activity.append("\(content.frameRate) fps")
            lines.append(activity.joined(separator: "  ·  "))
        }

        if let contact = content.primaryContact {
            let degrees = Int((contact.angle * 180 / .pi).rounded())
            lines.append(
                "size \(contact.size.formatted(.number.precision(.fractionLength(2))))"
                    + "  ·  axes \(contact.majorAxis.formatted(.number.precision(.fractionLength(1))))"
                    + " × \(contact.minorAxis.formatted(.number.precision(.fractionLength(1))))"
                    + "  ·  \(degrees)°"
            )
        } else if let tap = content.lastTap {
            lines.append(
                "last tap \(tap.strength.formatted(.percent.precision(.fractionLength(0))))"
                    + "  ·  size \(tap.size.formatted(.number.precision(.fractionLength(2))))"
            )
        }

        if !content.isLayoutRecognized {
            lines.append("unrecognized contact record layout")
        }
        return lines.joined(separator: "\n")
    }
}
