import AppKit

enum MainMenu {
    static func make() -> NSMenu {
        let mainMenu = NSMenu()
        mainMenu.addItem(submenuItem(applicationMenu()))
        mainMenu.addItem(submenuItem(viewMenu()))
        return mainMenu
    }

    static func contextMenu(devices: [MultitouchDevice]) -> NSMenu {
        let menu = NSMenu()
        if devices.count > 1 {
            for item in deviceItems(devices) { menu.addItem(item) }
            menu.addItem(.separator())
        }
        menu.addItem(readoutItem())
        menu.addItem(demoItem())
        menu.addItem(.separator())
        menu.addItem(quitItem())
        return menu
    }

    private static func deviceItems(_ devices: [MultitouchDevice]) -> [NSMenuItem] {
        devices.enumerated().map { index, device in
            let item = NSMenuItem(
                title: device.name,
                action: #selector(AppDelegate.selectDevice(_:)),
                keyEquivalent: ""
            )
            item.tag = index
            return item
        }
    }

    private static func applicationMenu() -> NSMenu {
        let name = ProcessInfo.processInfo.processName
        let menu = NSMenu(title: name)
        menu.addItem(
            withTitle: String(localized: "About \(name)"),
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        menu.addItem(.separator())
        menu.addItem(
            withTitle: String(localized: "Hide \(name)"),
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        let hideOthers = menu.addItem(
            withTitle: String(localized: "Hide Others"),
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        menu.addItem(
            withTitle: String(localized: "Show All"),
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        menu.addItem(.separator())
        menu.addItem(quitItem())
        return menu
    }

    private static func viewMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "View"))
        menu.addItem(readoutItem())
        menu.addItem(demoItem())
        return menu
    }

    private static func readoutItem() -> NSMenuItem {
        NSMenuItem(
            title: String(localized: "Show Readout"),
            action: #selector(AppDelegate.toggleReadout(_:)),
            keyEquivalent: "r"
        )
    }

    private static func demoItem() -> NSMenuItem {
        NSMenuItem(
            title: String(localized: "Demo Mode"),
            action: #selector(AppDelegate.toggleDemoMode(_:)),
            keyEquivalent: "d"
        )
    }

    private static func quitItem() -> NSMenuItem {
        NSMenuItem(
            title: String(localized: "Quit \(ProcessInfo.processInfo.processName)"),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
    }

    private static func submenuItem(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }
}
