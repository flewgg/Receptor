import Foundation
import IOKit

nonisolated final class MultitouchListener: @unchecked Sendable {
    typealias FrameHandler = @Sendable (MultitouchFrame) -> Void
    private typealias DeviceReference = MultitouchSupport.DeviceReference

    static let shared = MultitouchListener()

    let devices: [MultitouchDevice]
    private let deviceList: CFArray
    private let references: [DeviceReference]
    private let lock = NSLock()
    private var handler: FrameHandler = { _ in }
    private var devicesWithContacts: Set<Int> = []

    private init() {
        deviceList = MultitouchSupport.createDeviceList().takeRetainedValue()
        references = (deviceList as NSArray).map { Unmanaged.passUnretained($0 as AnyObject).toOpaque() }
        devices = references.compactMap(Self.describe)
    }

    func start(handler: @escaping FrameHandler) {
        lock.withLock { self.handler = handler }
        for device in references {
            MultitouchSupport.registerContactFrameCallback(device, Self.contactFrameCallback)
            MultitouchSupport.startDevice(device, 0)
        }
    }

    private func receive(_ records: UnsafeRawBufferPointer, from deviceID: Int) {
        let result = MultitouchRecordDecoder.decode(records)
        let handler: FrameHandler? = lock.withLock {
            let hadContacts = devicesWithContacts.contains(deviceID)
            if result.contacts.isEmpty {
                devicesWithContacts.remove(deviceID)
            } else {
                devicesWithContacts.insert(deviceID)
            }
            return hadContacts || !result.contacts.isEmpty ? handler : nil
        }

        handler?(
            MultitouchFrame(
                deviceID: deviceID,
                timestamp: ProcessInfo.processInfo.systemUptime,
                contacts: result.contacts,
                isLayoutRecognized: result.isLayoutRecognized
            )
        )
    }

    private static let contactFrameCallback: MultitouchSupport.ContactFrameCallback = { device, records, count, _, _ in
        shared.receive(
            UnsafeRawBufferPointer(start: records, count: Int(count) * MultitouchRecordDecoder.recordStride),
            from: Int(bitPattern: device)
        )
        return 0
    }

    private static func describe(_ device: DeviceReference) -> MultitouchDevice? {
        var width: Int32 = 0
        var height: Int32 = 0
        guard MultitouchSupport.surfaceDimensions(device, &width, &height) == 0 else { return nil }
        let isBuiltIn = MultitouchSupport.isBuiltIn(device)

        return MultitouchDevice(
            id: Int(bitPattern: device),
            name: isBuiltIn ? String(localized: "Built-in Trackpad") : productName(of: device),
            isBuiltIn: isBuiltIn,
            surfaceSize: SIMD2(Float(width), Float(height)) / 100
        )
    }

    private static func productName(of device: DeviceReference) -> String {
        var registryID: UInt64 = 0
        _ = MultitouchSupport.deviceID(device, &registryID)
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(registryID))
        defer { IOObjectRelease(service) }

        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        let product = IORegistryEntrySearchCFProperty(
            service, kIOServicePlane, "Product" as CFString, kCFAllocatorDefault, options
        )
        return product as? String ?? String(localized: "Trackpad")
    }
}
