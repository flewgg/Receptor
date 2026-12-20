import Foundation

nonisolated enum MultitouchSupport {
    typealias DeviceReference = UnsafeMutableRawPointer
    typealias ContactFrameCallback = @convention(c) (
        DeviceReference?, UnsafeMutableRawPointer?, Int32, Double, Int32
    ) -> Int32

    static let createDeviceList: @convention(c) () -> Unmanaged<CFArray> =
        symbol("MTDeviceCreateList")
    static let registerContactFrameCallback: @convention(c) (DeviceReference, ContactFrameCallback) -> Void =
        symbol("MTRegisterContactFrameCallback")
    static let startDevice: @convention(c) (DeviceReference, Int32) -> Void =
        symbol("MTDeviceStart")
    static let surfaceDimensions: @convention(c) (
        DeviceReference, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>
    ) -> Int32 = symbol("MTDeviceGetSensorSurfaceDimensions")
    static let isBuiltIn: @convention(c) (DeviceReference) -> Bool =
        symbol("MTDeviceIsBuiltIn")
    static let deviceID: @convention(c) (DeviceReference, UnsafeMutablePointer<UInt64>) -> Int32 =
        symbol("MTDeviceGetDeviceID")

    nonisolated(unsafe) private static let handle = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW
    )

    private static func symbol<Function>(_ name: String) -> Function {
        guard let pointer = dlsym(handle, name) else {
            fatalError("Could not load \(name) from MultitouchSupport")
        }
        return unsafeBitCast(pointer, to: Function.self)
    }
}
