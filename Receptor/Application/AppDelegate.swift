import AppKit

@main
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private static let showsReadoutKey = "ShowsReadout"
    private static let demoModeKey = "DemoMode"

    private lazy var padController = PadWindowController(devices: MultitouchListener.shared.devices)
    private lazy var demoDriver = DemoDriver { [padController] contacts, timestamp in
        padController.ingest(contacts, at: timestamp)
    }
    private let activity = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
        reason: "Drawing touches as they happen"
    )

    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.run()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [Self.showsReadoutKey: true])
        NSApplication.shared.mainMenu = MainMenu.make()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        padController.showsReadout = UserDefaults.standard.bool(forKey: Self.showsReadoutKey)
        padController.contextMenu = MainMenu.contextMenu(devices: padController.devices)
        padController.present()

        MultitouchListener.shared.start { frame in
            DispatchQueue.main.async {
                self.receive(frame)
            }
        }
        if UserDefaults.standard.bool(forKey: Self.demoModeKey) {
            demoDriver.start()
        }
    }

    private func receive(_ frame: MultitouchFrame) {
        guard !demoDriver.isRunning else { return }
        padController.ingest(frame)
    }

    @objc func toggleReadout(_ sender: Any?) {
        padController.showsReadout.toggle()
        UserDefaults.standard.set(padController.showsReadout, forKey: Self.showsReadoutKey)
    }

    @objc func toggleDemoMode(_ sender: Any?) {
        if demoDriver.isRunning {
            demoDriver.stop()
        } else {
            demoDriver.start()
        }
    }

    @objc func selectDevice(_ sender: NSMenuItem) {
        padController.select(padController.devices[sender.tag])
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleReadout(_:)):
            menuItem.state = padController.showsReadout ? .on : .off
        case #selector(toggleDemoMode(_:)):
            menuItem.state = demoDriver.isRunning ? .on : .off
        case #selector(selectDevice(_:)):
            menuItem.state = padController.devices[menuItem.tag] == padController.currentDevice ? .on : .off
        default:
            break
        }
        return true
    }
}
