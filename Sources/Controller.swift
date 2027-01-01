// Connects the held key, raw touches, gesture engine, sliders and on-screen pad.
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

    private var tap: CFMachPort?
    private var frozenAt: CGPoint?
    private var swallowingClick = false
    private var lastGestureWasSlider = false
    private var lastGestureEnd = Date.distantPast

    private var level = 0.0
    private var levelIsKnown = true
    private var steps = StepCounter(stepSize: 0.08)
    private var ticks = StepCounter(stepSize: 0.05)

    var isRunning: Bool { tap != nil }

    // MARK: Settings

    private var configURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("HoldPad/config.json")
    }

    func loadConfig() {
        guard let data = try? Data(contentsOf: configURL) else { return }
        if let saved = try? JSONDecoder().decode(Config.self, from: data) {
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
            // A ⌘-click, possibly the start of a drag.
            if held, case .waiting = engine.state { engine.handOver() }
        case .leftMouseUp:
            if swallowingClick {
                swallowingClick = false
                return true
            }
        default: break
        }
        return false
    }

    /// Clicks made while sliding are not passed on. All others are.
    private var clickBelongsToPad: Bool {
        switch engine.state {
        case .sliding: return true
        case .waiting, .system: return false
        case .idle: return lastGestureWasSlider && Date().timeIntervalSince(lastGestureEnd) < 0.5 // tap to click arrives late
        }
    }

    private func press() {
        held = true
        engine.reset()
        lastGestureWasSlider = false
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

        let before = engine.state
        for event in engine.process(touches) {
            switch event {
            case .began(let slider):
                freeze()
                begin(slider)
                draw(slider)
            case .moved(let slider, let delta):
                slide(slider, delta)
                draw(slider)
            case .handedToSystem:
                unfreeze()
                overlay.hide()
            case .ended:
                if case .sliding = before { lastGestureWasSlider = true } else { lastGestureWasSlider = false }
                lastGestureEnd = Date()
                unfreeze()
                overlay.hide(after: 0.5)
            }
        }
    }

    private func draw(_ slider: Slider) {
        if config.showOverlay { overlay.show(PadPicture(active: slider, level: level, levelIsKnown: levelIsKnown)) }
    }

    private func tick() {
        if config.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
    }

    // MARK: Sliders

    private func begin(_ slider: Slider) {
        steps = StepCounter(stepSize: 0.08)
        ticks = StepCounter(stepSize: 0.05)
        let current = slider == .volume ? Volume.get() : Brightness.get()
        level = current ?? 0.5
        levelIsKnown = current != nil
    }

    private func slide(_ slider: Slider, _ delta: Double) {
        let old = level
        level = min(1, max(0, level + delta * 1.2))
        guard level != old else { return }
        let worked = slider == .volume ? Volume.set(level) : Brightness.set(level)
        if !worked {
            levelIsKnown = false
            mediaStep(slider, delta)
        }
        if ticks.add(level - old) != 0 { tick() }
    }

    /// For displays and audio outputs that only react to the media keys.
    private func mediaStep(_ slider: Slider, _ delta: Double) {
        let count = steps.add(delta)
        guard count != 0 else { return }
        let key: Keys.Media = slider == .volume ? (count > 0 ? .volumeUp : .volumeDown) : (count > 0 ? .brightnessUp : .brightnessDown)
        for _ in 0..<abs(count) { Keys.media(key) }
    }
}

/// The tap is attached to the main run loop, so this always runs on the main thread.
private let tapCallback: CGEventTapCallBack = { _, type, event, _ in
    let swallow = MainActor.assumeIsolated { Controller.shared.handle(type, event) }
    return swallow ? nil : Unmanaged.passUnretained(event)
}
