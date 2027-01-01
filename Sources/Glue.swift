// Small wrappers that let AppKit controls and menu items call closures.
import AppKit

@MainActor
final class Handler: NSObject {
    private let run: (Any?) -> Void
    init(_ run: @escaping (Any?) -> Void) { self.run = run }
    @objc func fire(_ sender: Any?) { run(sender) }
}

@MainActor
enum UI {
    private static var key: UInt8 = 0

    /// Controls do not keep their target alive, so the handler is attached to the control.
    private static func attach(_ handler: Handler, to owner: NSObject) {
        objc_setAssociatedObject(owner, &key, handler, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    static func checkbox(_ title: String, _ on: Bool, _ change: @escaping (Bool) -> Void) -> NSButton {
        let handler = Handler { sender in change((sender as? NSButton)?.state == .on) }
        let box = NSButton(checkboxWithTitle: title, target: handler, action: #selector(Handler.fire(_:)))
        box.state = on ? .on : .off
        attach(handler, to: box)
        return box
    }

    static func popup(_ titles: [String], _ selected: Int, _ change: @escaping (Int) -> Void) -> NSPopUpButton {
        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        // Added one by one through the menu, because addItems drops repeated titles.
        for title in titles { popup.menu?.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: "")) }
        popup.selectItem(at: selected)
        let handler = Handler { sender in if let p = sender as? NSPopUpButton { change(p.indexOfSelectedItem) } }
        popup.target = handler
        popup.action = #selector(Handler.fire(_:))
        attach(handler, to: popup)
        return popup
    }

    static func menuItem(_ title: String, key keyEquivalent: String = "", _ action: @escaping () -> Void) -> NSMenuItem {
        let handler = Handler { _ in action() }
        let item = NSMenuItem(title: title, action: #selector(Handler.fire(_:)), keyEquivalent: keyEquivalent)
        item.target = handler
        attach(handler, to: item)
        return item
    }

    /// Lets ⌘W close the settings window.
    static func mainMenu() -> NSMenu {
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let main = NSMenu()
        for menu in [NSMenu(title: "HoldPad"), window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }
}
