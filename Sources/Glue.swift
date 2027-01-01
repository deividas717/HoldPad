// Small wrappers that let AppKit controls and menu items call closures.
import AppKit

@MainActor
final class Handler: NSObject, NSTextFieldDelegate {
    private let run: (Any?) -> Void
    init(_ run: @escaping (Any?) -> Void) { self.run = run }
    @objc func fire(_ sender: Any?) { run(sender) }
    func controlTextDidChange(_ note: Notification) { run(note.object) }
}

@MainActor
enum UI {
    private static var key: UInt8 = 0

    /// Controls do not keep their target alive, so the handler is attached to the control.
    private static func attach(_ handler: Handler, to owner: NSObject) {
        objc_setAssociatedObject(owner, &key, handler, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    static func button(_ title: String, _ action: @escaping () -> Void) -> NSButton {
        let handler = Handler { _ in action() }
        let button = NSButton(title: title, target: handler, action: #selector(Handler.fire(_:)))
        attach(handler, to: button)
        return button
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

    static func field(_ text: String, hint: String, _ change: @escaping (String) -> Void) -> NSTextField {
        let field = NSTextField(string: text)
        field.placeholderString = hint
        let handler = Handler { sender in if let f = sender as? NSTextField { change(f.stringValue) } }
        field.delegate = handler
        attach(handler, to: field)
        return field
    }

    static func menuItem(_ title: String, key keyEquivalent: String = "", _ action: @escaping () -> Void) -> NSMenuItem {
        let handler = Handler { _ in action() }
        let item = NSMenuItem(title: title, action: #selector(Handler.fire(_:)), keyEquivalent: keyEquivalent)
        item.target = handler
        attach(handler, to: item)
        return item
    }

    /// Without an Edit menu, copy and paste would not work in the settings text boxes.
    static func mainMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let main = NSMenu()
        for menu in [NSMenu(title: "HoldPad"), edit, window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }
}
