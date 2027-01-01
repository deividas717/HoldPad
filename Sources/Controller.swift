// Connects the held key, raw touches, gesture engine, actions and on-screen pad.
import AppKit
import ApplicationServices

@MainActor
final class Controller {
    static let shared = Controller()

    private(set) var config = Config()
    let overlay = Overlay()

    private var engine = PadEngine()
    private var device = 0
    private var held = false
    private var layout = Layout(bundleID: nil, name: "Default")

    private var tap: CFMachPort?
    private var frozenAt: CGPoint?
    private var swallowingClick = false
    private var lastGestureTakesClicks = false
    private var lastGestureEnd = Date.distantPast

    private var level = 0.0
    private var scrollRest = 0.0
    private var steps = StepCounter(stepSize: 0.08)
    private var ticks = StepCounter(stepSize: 0.05)

    private(set) var teachingName: String?
    private var teachingSamples: [[Pt]] = []
    private var teachingDone: (([[Pt]]) -> Void)?

    var isRunning: Bool { tap != nil }

    // MARK: Settings

    private var configURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("HoldPad/config.json")
    }

    func loadConfig() {
        guard let data = try? Data(contentsOf: configURL) else { return }
        if let saved = try? JSONDecoder().decode(Config.self, from: data), !saved.layouts.isEmpty {
            config = saved
        } else {
            // Unreadable settings are set aside, not overwritten.
            let backup = configURL.deletingPathExtension().appendingPathExtension("unreadable.json")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: configURL, to: backup)
        }
    }

    func update(_ change: (inout Config) -> Void) {
        change(&config)
        if !config.enabled { release() }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(config).write(to: configURL, options: .atomic)
        } catch {
            NSLog("HoldPad could not save settings: %@", "\(error)")
        }
    }

    // MARK: Start and stop

    /// Returns false until the Accessibility permission is granted.
    func start() -> Bool {
        if tap != nil { return true }
        guard AXIsProcessTrusted() else { return false }
        let types: [CGEventType] = [.flagsChanged, .keyDown, .mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: tapCallback, userInfo: nil) else { return false }
        tap = port
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)

        Trackpads.shared.onFrame = { device, touches in Controller.shared.frame(device, touches) }
        Trackpads.shared.start()
        RecentApps.shared.start()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                Controller.shared.release()
                Trackpads.shared.start()
            }
        }
        return true
    }

    /// Hands the trackpad back to macOS straight away.
    func release() {
        held = false
        engine.reset()
        unfreeze()
        overlay.hide()
    }

    // MARK: Keyboard and mouse events

    /// Returns true when the event should be swallowed.
    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            release()
            if let tap = tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        if event.getIntegerValueField(.eventSourceUserData) == Keys.marker { return false }

        switch type {
        case .flagsChanged:
            let now = config.enabled && config.holdKey.isHeldAlone(flags: event.flags.rawValue)
            if now && !held { press() } else if !now && held { release() }
        case .keyDown:
            // An ordinary shortcut such as ⌘C: step aside until the key is pressed again.
            if held { release() }
        case .mouseMoved, .leftMouseDragged:
            if let anchor = frozenAt {
                CGWarpMouseCursorPosition(anchor)
                return true
            }
        case .leftMouseDown:
            if held && clickBelongsToPad {
                swallowingClick = true
                return true
            }
        case .leftMouseUp:
            if swallowingClick {
                swallowingClick = false
                return true
            }
        default: break
        }
        return false
    }

    /// Clicks on sliders and buttons, or while drawing, are not passed on. A still press in the middle is.
    private var clickBelongsToPad: Bool {
        switch engine.state {
        case .tracking(.middle): return engine.travelled > PadEngine.tapSlop
        case .tracking: return true
        case .system: return false
        case .idle: return lastGestureTakesClicks && Date().timeIntervalSince(lastGestureEnd) < 0.5 // tap to click arrives late
        }
    }

    private func press() {
        held = true
        engine.reset()
        lastGestureTakesClicks = false
        layout = config.layout(for: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        Trackpads.shared.refreshIfChanged()
    }

    private func freeze() {
        guard frozenAt == nil else { return }
        frozenAt = CGEvent(source: nil)?.location
        CGAssociateMouseAndMouseCursorPosition(0)
    }

    private func unfreeze() {
        guard frozenAt != nil else { return }
        frozenAt = nil
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    // MARK: Touches

    private func frame(_ source: Int, _ touches: [Touch]) {
        guard held else { return }
        if engine.state == .idle { device = source } else if source != device { return }

        let zoneBefore = engine.state
        let moved = engine.travelled > PadEngine.tapSlop
        let events = engine.process(touches, layout: layout)
        for event in events {
            switch event {
            case .began(let zone):
                freeze()
                if case .slider(let edge) = zone { beginSlider(edge) }
            case .slider(let edge, let delta):
                slide(role(of: edge), delta)
            case .button(let index):
                if layout.buttons.indices.contains(index) {
                    tick()
                    ActionRunner.run(layout.buttons[index])
                }
            case .shape(let stroke):
                finishStroke(stroke)
            case .tap:
                break
            case .handedToSystem:
                unfreeze()
                overlay.hide()
            case .ended:
                if case .tracking(let zone) = zoneBefore { lastGestureTakesClicks = zone != .middle || moved } else { lastGestureTakesClicks = false }
                lastGestureEnd = Date()
                unfreeze()
                overlay.hide(after: 0.5)
            }
        }
        if case .tracking(let zone) = engine.state { draw(zone, touches.first?.pos) }
    }

    private func draw(_ zone: Zone, _ finger: Pt?) {
        // A still finger in the middle may just be a click, so nothing is shown yet.
        guard config.showOverlay || teachingName != nil else { return }
        if zone == .middle && engine.travelled <= PadEngine.tapSlop && teachingName == nil { return }
        var edge: Edge?
        if case .slider(let e) = zone { edge = e }
        overlay.show(PadPicture(
            layout: layout, activeEdge: edge, level: edge.map { role(of: $0).isStepped || role(of: $0) == .scroll ? nil : level } ?? nil,
            button: engine.hoveredButton, stroke: zone == .middle ? engine.path : [], finger: finger,
            caption: edge.map { role(of: $0).title } ?? caption(zone)))
    }

    private func caption(_ zone: Zone) -> String {
        if zone == .buttons, let i = engine.hoveredButton, layout.buttons.indices.contains(i) { return layout.buttons[i].kind.title }
        return teachingName.map { "Drawing “\($0)”" } ?? ""
    }

    private func tick() {
        if config.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
    }

    // MARK: Sliders

    private func role(of edge: Edge) -> SliderRole {
        switch edge {
        case .left: return layout.left
        case .right: return layout.right
        case .bottom: return layout.bottom
        }
    }

    private func beginSlider(_ edge: Edge) {
        steps = StepCounter(stepSize: 0.08)
        ticks = StepCounter(stepSize: 0.05)
        scrollRest = 0
        switch role(of: edge) {
        case .volume: level = Volume.get() ?? 0.5
        case .brightness: level = Brightness.get() ?? 0.5
        default: level = 0
        }
    }

    private func slide(_ role: SliderRole, _ delta: Double) {
        switch role {
        case .off: break
        case .volume, .brightness:
            let old = level
            level = min(1, max(0, level + delta * 1.2))
            guard level != old else { return }
            let worked = role == .volume ? Volume.set(level) : Brightness.set(level)
            if !worked { mediaStep(role, delta) }
            if ticks.add(level - old) != 0 { tick() }
        case .scroll:
            scrollRest += delta * 1800
            let pixels = scrollRest.rounded(.towardZero)
            scrollRest -= pixels
            if pixels != 0 { Keys.scroll(pixels: Int32(pixels)) }
        case .zoom: step(delta, up: "cmd+=", down: "cmd+-")
        case .tabs: step(delta, up: "ctrl+tab", down: "ctrl+shift+tab")
        case .undo: step(delta, up: "cmd+shift+z", down: "cmd+z")
        case .seek: step(delta, up: "right", down: "left")
        }
    }

    private func step(_ delta: Double, up: String, down: String) {
        let count = steps.add(delta)
        guard count != 0 else { return }
        for _ in 0..<abs(count) { Keys.press(count > 0 ? up : down) }
        tick()
    }

    /// For displays and audio outputs that only react to the media keys.
    private func mediaStep(_ role: SliderRole, _ delta: Double) {
        let count = steps.add(delta)
        guard count != 0 else { return }
        let key: Keys.Media = role == .volume ? (count > 0 ? .volumeUp : .volumeDown) : (count > 0 ? .brightnessUp : .brightnessDown)
        for _ in 0..<abs(count) { Keys.media(key) }
    }

    // MARK: Shapes

    private func finishStroke(_ stroke: [Pt]) {
        if teachingName != nil { return collectSample(stroke) }
        guard let shape = Recognizer.match(stroke, in: layout.shapes) else {
            overlay.note("No match")
            return
        }
        overlay.note("\(shape.name): \(shape.action.kind.title)")
        tick()
        ActionRunner.run(shape.action)
    }

    func teach(_ name: String, done: @escaping ([[Pt]]) -> Void) {
        teachingName = name
        teachingSamples = []
        teachingDone = done
        overlay.message("Hold \(config.holdKey.title) and draw “\(name)” (1 of 3)")
    }

    func cancelTeaching() {
        teachingName = nil
        teachingDone = nil
        overlay.hide()
    }

    private func collectSample(_ stroke: [Pt]) {
        guard let name = teachingName else { return }
        if let first = teachingSamples.first, Recognizer.distance(stroke, first) > Recognizer.threshold * 1.6 {
            teachingSamples = []
            overlay.message("Those didn’t look alike. Draw “\(name)” again (1 of 3)")
            return
        }
        teachingSamples.append(stroke)
        tick()
        if teachingSamples.count < 3 {
            overlay.message("Good. Again (\(teachingSamples.count + 1) of 3)")
            return
        }
        let samples = teachingSamples, done = teachingDone
        teachingName = nil
        teachingDone = nil
        overlay.note("Learned “\(name)”")
        done?(samples)
    }
}

/// The tap is attached to the main run loop, so this always runs on the main thread.
private let tapCallback: CGEventTapCallBack = { _, type, event, _ in
    let swallow = MainActor.assumeIsolated { Controller.shared.handle(type, event) }
    return swallow ? nil : Unmanaged.passUnretained(event)
}
