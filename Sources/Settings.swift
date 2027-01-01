// The settings window.
import AppKit
import ServiceManagement

@MainActor
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
final class SettingsWindow {
    static let shared = SettingsWindow()

    private let window: NSWindow
    private let stack = NSStackView()

    private var controller: Controller { Controller.shared }

    private init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 170),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "HoldPad Settings"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 520, height: 170)

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        let page = FlippedView()
        page.translatesAutoresizingMaskIntoConstraints = false
        page.addSubview(stack)
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.documentView = page
        window.contentView = scroll
        NSLayoutConstraint.activate([
            page.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            page.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            page.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            stack.topAnchor.constraint(equalTo: page.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: page.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: page.bottomAnchor, constant: -20),
        ])
        window.center()
    }

    func show() {
        rebuild()
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: Building the page

    private func rebuild() {
        for view in stack.arrangedSubviews { view.removeFromSuperview() }
        general()
        hint("Hold the key and slide one finger along the left edge for brightness or the right edge for volume.")
    }

    /// Rebuilding removes the control that is being used, so it waits for the click to finish.
    private func rebuildSoon() {
        DispatchQueue.main.async { MainActor.assumeIsolated { SettingsWindow.shared.rebuild() } }
    }

    private func hint(_ text: String) {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        stack.addArrangedSubview(label)
    }

    private func row(_ title: String?, _ views: [NSView]) {
        var all = views
        if let title = title {
            let label = NSTextField(labelWithString: title)
            label.lineBreakMode = .byTruncatingTail
            label.widthAnchor.constraint(equalToConstant: 110).isActive = true
            all.insert(label, at: 0)
        }
        let row = NSStackView(views: all)
        row.orientation = .horizontal
        row.spacing = 8
        stack.addArrangedSubview(row)
    }

    private func general() {
        let config = controller.config
        let keys = HoldKey.allCases
        row("Hold key", [UI.popup(keys.map { $0.title }, keys.firstIndex(of: config.holdKey) ?? 0) { [weak self] i in
            self?.controller.update { $0.holdKey = keys[i] }
        }])
        row(nil, [
            UI.checkbox("Show the pad on screen", config.showOverlay) { [weak self] on in self?.controller.update { $0.showOverlay = on } },
            UI.checkbox("Haptic ticks", config.haptics) { [weak self] on in self?.controller.update { $0.haptics = on } },
            UI.checkbox("Open at login", SMAppService.mainApp.status == .enabled) { [weak self] on in self?.openAtLogin(on) },
        ])
    }

    private func openAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            alert("Couldn’t change the login setting", "\(error.localizedDescription)")
        }
        rebuildSoon()
    }

    private func alert(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}
