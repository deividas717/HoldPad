// The settings window.
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
final class SettingsWindow {
    static let shared = SettingsWindow()

    private let window: NSWindow
    private let stack = NSStackView()
    private var selected = 0
    private var newShapeName = ""

    private var controller: Controller { Controller.shared }
    private var layout: Layout { controller.config.layouts[selected] }

    private init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 640),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "HoldPad Settings"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 560, height: 400)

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
        if !controller.config.layouts.indices.contains(selected) { selected = 0 }
        for view in stack.arrangedSubviews { view.removeFromSuperview() }
        general()
        layoutPicker()
        sliders()
        buttons()
        shapes()
    }

    /// Rebuilding removes the control that is being used, so it waits for the click to finish.
    private func rebuildSoon() {
        DispatchQueue.main.async { MainActor.assumeIsolated { SettingsWindow.shared.rebuild() } }
    }

    private func edit(_ change: (inout Layout) -> Void) {
        let i = selected
        controller.update { change(&$0.layouts[i]) }
    }

    private func heading(_ text: String) {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        if let last = stack.arrangedSubviews.last { stack.setCustomSpacing(20, after: last) }
        stack.addArrangedSubview(label)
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
        heading("General")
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

    private func layoutPicker() {
        heading("Layout")
        let names = controller.config.layouts.map { $0.name }
        var views: [NSView] = [
            UI.popup(names, selected) { [weak self] i in
                self?.selected = i
                self?.rebuildSoon()
            },
            UI.button("Add App…") { [weak self] in self?.addApp() },
        ]
        if selected > 0 {
            views.append(UI.button("Remove") { [weak self] in
                guard let self = self else { return }
                let i = self.selected
                self.selected = 0
                self.controller.update { $0.layouts.remove(at: i) }
                self.rebuildSoon()
            })
        }
        row("Editing", views)
        hint(selected == 0 ? "Used in every app that has no layout of its own." : "Used while \(layout.name) is in front.")
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        if let i = controller.config.layouts.firstIndex(where: { $0.bundleID == id }) {
            selected = i
        } else {
            var copy = controller.config.layouts[0]
            copy.bundleID = id
            copy.name = url.deletingPathExtension().lastPathComponent
            controller.update { $0.layouts.append(copy) }
            selected = controller.config.layouts.count - 1
        }
        rebuildSoon()
    }

    private func sliders() {
        heading("Sliders")
        slider("Left edge", \.left)
        slider("Right edge", \.right)
        slider("Bottom edge", \.bottom)
    }

    private func slider(_ title: String, _ path: WritableKeyPath<Layout, SliderRole>) {
        let roles = SliderRole.allCases
        row(title, [UI.popup(roles.map { $0.title }, roles.firstIndex(of: layout[keyPath: path]) ?? 0) { [weak self] i in
            self?.edit { $0[keyPath: path] = roles[i] }
        }])
    }

    private func actionViews(_ path: WritableKeyPath<Layout, PadAction>) -> [NSView] {
        let kinds = ActionKind.allCases
        let action = layout[keyPath: path]
        var views: [NSView] = [UI.popup(kinds.map { $0.title }, kinds.firstIndex(of: action.kind) ?? 0) { [weak self] i in
            self?.edit { $0[keyPath: path] = PadAction(kinds[i]) }
            self?.rebuildSoon()
        }]
        if let hint = action.kind.argumentHint {
            let field = UI.field(action.argument, hint: hint) { [weak self] text in
                self?.edit { $0[keyPath: path].argument = text }
            }
            field.widthAnchor.constraint(equalToConstant: 170).isActive = true
            views.append(field)
        }
        return views
    }

    private func buttons() {
        heading("Buttons along the top")
        for i in layout.buttons.indices {
            row("Button \(i + 1)", actionViews(\Layout.buttons[i]) + [UI.button("Remove") { [weak self] in
                self?.edit { $0.buttons.remove(at: i) }
                self?.rebuildSoon()
            }])
        }
        if layout.buttons.count < Layout.maxButtons {
            stack.addArrangedSubview(UI.button("Add Button") { [weak self] in
                self?.edit { $0.buttons.append(PadAction()) }
                self?.rebuildSoon()
            })
        }
    }

    private func shapes() {
        heading("Shapes drawn in the middle")
        for i in layout.shapes.indices {
            row(layout.shapes[i].name, actionViews(\Layout.shapes[i].action) + [UI.button("Remove") { [weak self] in
                self?.edit { $0.shapes.remove(at: i) }
                self?.rebuildSoon()
            }])
        }
        if let name = controller.teachingName {
            row(nil, [
                NSTextField(labelWithString: "Hold \(controller.config.holdKey.title) and draw “\(name)” three times."),
                UI.button("Cancel") { [weak self] in
                    self?.controller.cancelTeaching()
                    self?.rebuildSoon()
                },
            ])
            return
        }
        let field = UI.field(newShapeName, hint: "Name of a new shape") { [weak self] text in self?.newShapeName = text }
        field.widthAnchor.constraint(equalToConstant: 180).isActive = true
        row(nil, [field, UI.button("Teach by Drawing") { [weak self] in self?.teach() }])
    }

    private func teach() {
        let name = newShapeName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return alert("Name the shape first", "Type a name, then draw it three times.") }
        guard controller.isRunning, controller.config.enabled else {
            return alert("HoldPad isn’t active", "Turn it on and allow Accessibility from the menu bar icon first.")
        }
        // Kept by identity, because the selected layout could change while drawing.
        let target = layout.bundleID
        controller.teach(name) { [weak self] samples in self?.learned(name, samples, target) }
        rebuildSoon()
    }

    private func learned(_ name: String, _ samples: [[Pt]], _ target: String?) {
        guard let i = controller.config.layouts.firstIndex(where: { $0.bundleID == target }) else { return rebuildSoon() }
        let others = controller.config.layouts[i].shapes.filter { $0.name != name }
        let clash = Recognizer.similar(to: samples, in: others)
        controller.update { config in
            if let old = config.layouts[i].shapes.firstIndex(where: { $0.name == name }) {
                config.layouts[i].shapes[old].samples = samples
            } else {
                config.layouts[i].shapes.append(Shape(name: name, samples: samples, action: PadAction()))
            }
        }
        newShapeName = ""
        rebuildSoon()
        if let clash = clash {
            // Not from inside the touch handler: an alert there would block it.
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    SettingsWindow.shared.alert("“\(name)” looks a lot like “\(clash.name)”", "HoldPad may not tell them apart. Consider removing one or drawing it differently.")
                }
            }
        }
    }

    private func alert(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}
