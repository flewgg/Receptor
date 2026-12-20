import AppKit

extension NSScreen {
    static let typicalPointsPerMillimeter: CGFloat = 5

    var pointsPerMillimeter: CGFloat {
        let displayID = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! CGDirectDisplayID
        let density = frame.width / CGDisplayScreenSize(displayID).width
        return (1.5...15).contains(density) ? density : Self.typicalPointsPerMillimeter
    }
}
