// App start-up and the menu bar icon.
import AppKit
import ApplicationServices

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static let shared = AppDelegate()
    private var status: NSStatusItem?
    private var retry: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.mainMenu = UI.mainMenu()
        Controller.shared.loadConfig()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "hand.point.up.left.fill", accessibilityDescription: "HoldPad")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        status = item

        if !Controller.shared.start() {
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            // Starts by itself once the permission is switched on.
            retry = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { timer in
                let started = MainActor.assumeIsolated { Controller.shared.start() }
                if started { timer.invalidate() }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        Controller.shared.release()
        Trackpads.shared.stop()
    }

    /// Opening the app again shows the settings, in case the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindow.shared.show()
        return true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let controller = Controller.shared
        let line: String
        if !controller.isRunning {
            line = "Waiting for Accessibility permission"
        } else if Trackpads.shared.count == 0 {
            line = "No trackpad found"
        } else {
            line = "Hold \(controller.config.holdKey.title) and slide up or down on the trackpad"
        }
        menu.addItem(NSMenuItem(title: line, action: nil, keyEquivalent: ""))
        if !controller.isRunning {
            menu.addItem(UI.menuItem("Open Accessibility Settings…") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    _ = NSWorkspace.shared.open(url)
                }
            })
        }
        menu.addItem(.separator())
        let toggle = UI.menuItem("Enabled") { Controller.shared.update { $0.enabled.toggle() } }
        toggle.state = controller.config.enabled ? .on : .off
        menu.addItem(toggle)
        menu.addItem(UI.menuItem("Settings…", key: ",") { SettingsWindow.shared.show() })
        menu.addItem(.separator())
        menu.addItem(UI.menuItem("Quit HoldPad", key: "q") { NSApplication.shared.terminate(nil) })
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.delegate = AppDelegate.shared
    app.run()
}
