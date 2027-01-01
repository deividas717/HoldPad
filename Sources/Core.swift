// Platform-independent logic: settings model, gesture engine, shape recogniser.
import Foundation

struct Pt: Codable, Equatable {
    var x: Double
    var y: Double
    func distance(to p: Pt) -> Double { ((x - p.x) * (x - p.x) + (y - p.y) * (y - p.y)).squareRoot() }
}

// MARK: - Settings model

enum SliderRole: String, Codable, CaseIterable {
    case off, volume, brightness, scroll, zoom, tabs, undo, seek
    var title: String {
        switch self {
        case .off: return "Off"
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        case .scroll: return "Scroll"
        case .zoom: return "Zoom"
        case .tabs: return "Switch tabs"
        case .undo: return "Undo / redo"
        case .seek: return "Playback position (arrow keys)"
        }
    }
    /// Sliders that press a key once per step instead of moving continuously.
    var isStepped: Bool { [.zoom, .tabs, .undo, .seek].contains(self) }
}

enum ActionKind: String, Codable, CaseIterable {
    case none
    case playPause, nextTrack, previousTrack, volumeUp, volumeDown, mute
    case brightnessUp, brightnessDown, sleepDisplay, lockScreen
    case screenshot, screenshotArea, screenshotTools
    case missionControl, appWindows, showDesktop, spotlight
    case copy, paste, cut, undo, redo, selectAll
    case newTab, closeTab, nextTab, previousTab, back, forward, reload, minimize, fullScreen, lastApp
    case open, shortcutKeys, typeText, runShortcut

    var title: String {
        switch self {
        case .none: return "Do nothing"
        case .playPause: return "Play / pause"
        case .nextTrack: return "Next track"
        case .previousTrack: return "Previous track"
        case .volumeUp: return "Volume up"
        case .volumeDown: return "Volume down"
        case .mute: return "Mute"
        case .brightnessUp: return "Brightness up"
        case .brightnessDown: return "Brightness down"
        case .sleepDisplay: return "Sleep display"
        case .lockScreen: return "Lock screen"
        case .screenshot: return "Screenshot"
        case .screenshotArea: return "Screenshot area"
        case .screenshotTools: return "Screenshot tools"
        case .missionControl: return "Mission Control"
        case .appWindows: return "App windows"
        case .showDesktop: return "Show desktop"
        case .spotlight: return "Spotlight"
        case .copy: return "Copy"
        case .paste: return "Paste"
        case .cut: return "Cut"
        case .undo: return "Undo"
        case .redo: return "Redo"
        case .selectAll: return "Select all"
        case .newTab: return "New tab"
        case .closeTab: return "Close tab or window"
        case .nextTab: return "Next tab"
        case .previousTab: return "Previous tab"
        case .back: return "Back"
        case .forward: return "Forward"
        case .reload: return "Reload"
        case .minimize: return "Minimize"
        case .fullScreen: return "Full screen"
        case .lastApp: return "Switch to last app"
        case .open: return "Open app, file or link…"
        case .shortcutKeys: return "Press keys…"
        case .typeText: return "Type text…"
        case .runShortcut: return "Run a Shortcut…"
        }
    }

    /// Hint for the text box, or nil when the action needs no extra value.
    var argumentHint: String? {
        switch self {
        case .open: return "Safari, ~/Documents or https://…"
        case .shortcutKeys: return "cmd+shift+k"
        case .typeText: return "Text to type"
        case .runShortcut: return "Shortcut name"
        default: return nil
        }
    }

    /// SF Symbol drawn on the on-screen pad.
    var symbol: String {
        switch self {
        case .none: return "circle.dotted"
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.fill"
        case .previousTrack: return "backward.fill"
        case .volumeUp: return "speaker.wave.3.fill"
        case .volumeDown: return "speaker.wave.1.fill"
        case .mute: return "speaker.slash.fill"
        case .brightnessUp: return "sun.max.fill"
        case .brightnessDown: return "sun.min.fill"
        case .sleepDisplay: return "moon.fill"
        case .lockScreen: return "lock.fill"
        case .screenshot, .screenshotArea, .screenshotTools: return "camera.viewfinder"
        case .missionControl, .appWindows: return "rectangle.3.group"
        case .showDesktop: return "menubar.dock.rectangle"
        case .spotlight: return "magnifyingglass"
        case .copy: return "doc.on.doc"
        case .paste: return "doc.on.clipboard"
        case .cut: return "scissors"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .selectAll: return "selection.pin.in.out"
        case .newTab: return "plus"
        case .closeTab: return "xmark"
        case .nextTab, .forward: return "chevron.right"
        case .previousTab, .back: return "chevron.left"
        case .reload: return "arrow.clockwise"
        case .minimize: return "minus"
        case .fullScreen: return "arrow.up.left.and.arrow.down.right"
        case .lastApp: return "arrow.left.arrow.right"
        case .open: return "arrow.up.forward.app"
        case .shortcutKeys: return "keyboard"
        case .typeText: return "text.cursor"
        case .runShortcut: return "bolt.fill"
        }
    }
}

struct PadAction: Codable, Equatable {
    var kind: ActionKind = .none
    var argument: String = ""
    init(_ kind: ActionKind = .none, _ argument: String = "") {
        self.kind = kind
        self.argument = argument
    }
}

struct Shape: Codable, Equatable {
    var name: String
    var samples: [[Pt]]
    var action: PadAction
}

struct Layout: Codable, Equatable {
    /// nil for the default layout.
    var bundleID: String?
    var name: String
    var left: SliderRole = .brightness
    var right: SliderRole = .volume
    var bottom: SliderRole = .off
    var buttons: [PadAction] = [PadAction(.previousTrack), PadAction(.playPause), PadAction(.nextTrack)]
    var shapes: [Shape] = Shape.starters

    static let maxButtons = 8
}

extension Shape {
    static var starters: [Shape] {
        let circle = (0...40).map { i -> Pt in
            let a = Double.pi / 2 + 2 * Double.pi * Double(i) / 40
            return Pt(x: 0.5 + 0.3 * cos(a), y: 0.5 + 0.3 * sin(a))
        }
        let tick = [Pt(x: 0.2, y: 0.5), Pt(x: 0.4, y: 0.25), Pt(x: 0.8, y: 0.8)]
        let zed = [Pt(x: 0.2, y: 0.8), Pt(x: 0.8, y: 0.8), Pt(x: 0.2, y: 0.2), Pt(x: 0.8, y: 0.2)]
        return [
            Shape(name: "Circle", samples: [circle], action: PadAction(.missionControl)),
            Shape(name: "Tick", samples: [tick], action: PadAction(.screenshotArea)),
            Shape(name: "Z", samples: [zed], action: PadAction(.undo)),
        ]
    }
}

enum HoldKey: String, Codable, CaseIterable {
    case eitherCommand, rightCommand, leftCommand, rightOption, leftOption, control, fn
    var title: String {
        switch self {
        case .eitherCommand: return "Left or right ⌘"
        case .rightCommand: return "Right ⌘"
        case .leftCommand: return "Left ⌘"
        case .rightOption: return "Right ⌥"
        case .leftOption: return "Left ⌥"
        case .control: return "Left ⌃"
        case .fn: return "fn"
        }
    }
    /// Device-dependent bits in the event flags. Any one of them counts as holding the key.
    var mask: UInt64 {
        switch self {
        case .eitherCommand: return 0x08 | 0x10
        case .rightCommand: return 0x10
        case .leftCommand: return 0x08
        case .rightOption: return 0x40
        case .leftOption: return 0x20
        case .control: return 0x01
        case .fn: return 0x800000
        }
    }
    static let allModifierBits: UInt64 = 0x01 | 0x02 | 0x04 | 0x08 | 0x10 | 0x20 | 0x40 | 0x2000 | 0x800000

    /// True when this key is the only modifier held.
    func isHeldAlone(flags: UInt64) -> Bool {
        let down = flags & HoldKey.allModifierBits
        return down != 0 && down & ~mask == 0
    }
}

struct Config: Codable, Equatable {
    var enabled = true
    var holdKey: HoldKey = .eitherCommand
    var showOverlay = true
    var haptics = true
    /// The first layout is always the default one.
    var layouts: [Layout] = [Layout(bundleID: nil, name: "Default")]

    func layout(for bundleID: String?) -> Layout {
        if let id = bundleID, let match = layouts.first(where: { $0.bundleID == id }) { return match }
        return layouts.first ?? Layout(bundleID: nil, name: "Default")
    }
}

// MARK: - Zones

enum Edge: Equatable { case left, right, bottom }

enum Zone: Equatable {
    case slider(Edge)
    case buttons
    case middle

    static let sideWidth = 0.12
    static let topHeight = 0.20
    static let bottomHeight = 0.14

    /// Point is normalised, with (0, 0) at the bottom left of the trackpad.
    static func at(_ p: Pt, in layout: Layout) -> Zone {
        if !layout.buttons.isEmpty && p.y >= 1 - topHeight { return .buttons }
        if layout.left != .off && p.x <= sideWidth { return .slider(.left) }
        if layout.right != .off && p.x >= 1 - sideWidth { return .slider(.right) }
        if layout.bottom != .off && p.y <= bottomHeight { return .slider(.bottom) }
        return .middle
    }

    static func buttonIndex(_ p: Pt, count: Int) -> Int? {
        guard count > 0, p.y >= 1 - topHeight - 0.04 else { return nil }
        return min(count - 1, max(0, Int(p.x * Double(count))))
    }
}

// MARK: - Gesture engine

struct Touch: Equatable {
    var id: Int
    var pos: Pt
}

enum PadEvent: Equatable {
    case began(Zone)
    case slider(Edge, Double)
    case button(Int)
    case shape([Pt])
    case tap
    /// Two or more fingers: the gesture belongs to macOS.
    case handedToSystem
    case ended
}

/// Turns raw finger frames into pad events. One finger drives the pad; more fingers hand over to macOS.
struct PadEngine {
    enum State: Equatable { case idle, tracking(Zone), system }
    private(set) var state: State = .idle
    private(set) var path: [Pt] = []
    private(set) var hoveredButton: Int?
    private var finger = 0
    private(set) var travelled = 0.0

    static let tapSlop = 0.03
    static let minimumStroke = 0.15

    mutating func reset() { self = PadEngine() }

    mutating func process(_ touches: [Touch], layout: Layout) -> [PadEvent] {
        if touches.isEmpty {
            defer { reset() }
            return finish(layout)
        }
        switch state {
        case .system:
            return []
        case .idle:
            guard touches.count == 1 else {
                state = .system
                return [.handedToSystem]
            }
            return begin(touches[0], layout)
        case .tracking(let zone):
            guard touches.count == 1, touches[0].id == finger else {
                self = PadEngine()
                state = .system
                return [.handedToSystem]
            }
            return move(touches[0].pos, zone, layout)
        }
    }

    private mutating func begin(_ t: Touch, _ layout: Layout) -> [PadEvent] {
        let zone = Zone.at(t.pos, in: layout)
        finger = t.id
        path = [t.pos]
        travelled = 0
        state = .tracking(zone)
        hoveredButton = zone == .buttons ? Zone.buttonIndex(t.pos, count: layout.buttons.count) : nil
        return [.began(zone)]
    }

    private mutating func move(_ p: Pt, _ zone: Zone, _ layout: Layout) -> [PadEvent] {
        guard let last = path.last, last != p else { return [] }
        travelled += last.distance(to: p)
        path.append(p)
        switch zone {
        case .slider(let edge):
            let delta = edge == .bottom ? p.x - last.x : p.y - last.y
            return delta == 0 ? [] : [.slider(edge, delta)]
        case .buttons:
            hoveredButton = Zone.buttonIndex(p, count: layout.buttons.count)
            return []
        case .middle:
            return []
        }
    }

    private func finish(_ layout: Layout) -> [PadEvent] {
        guard case .tracking(let zone) = state else { return state == .system ? [.ended] : [] }
        switch zone {
        case .slider:
            return [.ended]
        case .buttons:
            if let i = hoveredButton { return [.button(i), .ended] }
            return [.ended]
        case .middle:
            if travelled <= PadEngine.tapSlop { return [.tap, .ended] }
            if travelled >= PadEngine.minimumStroke { return [.shape(path), .ended] }
            return [.ended]
        }
    }
}

/// Converts slider movement into whole steps, keeping the remainder.
struct StepCounter {
    var stepSize: Double
    private var rest = 0.0
    init(stepSize: Double) { self.stepSize = stepSize }
    mutating func add(_ delta: Double) -> Int {
        rest += delta
        let steps = (rest / stepSize).rounded(.towardZero)
        rest -= steps * stepSize
        return Int(steps)
    }
}

// MARK: - Shape recogniser

enum Recognizer {
    static let points = 48
    /// Average distance between matching points, as a share of the shape's size.
    static let threshold = 0.11
    /// The best match must beat the runner-up by this much.
    static let margin = 0.02
    /// Trackpads are wider than tall, so x is stretched to keep circles round.
    static let aspect = 1.55

    static func match(_ stroke: [Pt], in shapes: [Shape]) -> Shape? {
        var ranked: [(shape: Shape, d: Double)] = []
        for shape in shapes {
            let d = distance(stroke, to: shape)
            if d.isFinite { ranked.append((shape, d)) }
        }
        ranked.sort { $0.d < $1.d }
        guard let best = ranked.first, best.d <= threshold else { return nil }
        if ranked.count > 1, ranked[1].d - best.d < margin { return nil }
        return best.shape
    }

    static func distance(_ stroke: [Pt], to shape: Shape) -> Double {
        shape.samples.map { distance(stroke, $0) }.min() ?? .infinity
    }

    static func distance(_ a: [Pt], _ b: [Pt]) -> Double {
        guard let p = normalise(a), let q = normalise(b) else { return .infinity }
        guard isClosed(p) && isClosed(q) else {
            // People rarely draw perfectly upright, so small tilts are allowed.
            return tilts.map { mean(rotate(p, $0), q, shift: 0) }.min() ?? .infinity
        }
        // Closed shapes may start anywhere and run either way round.
        let back = Array(q.reversed())
        var best = Double.infinity
        for s in 0..<points {
            best = min(best, mean(p, q, shift: s), mean(p, back, shift: s))
        }
        return best
    }

    /// Shapes already in the list that a new one could be confused with.
    static func similar(to samples: [[Pt]], in shapes: [Shape]) -> Shape? {
        shapes.first { shape in samples.contains { distance($0, to: shape) <= threshold } }
    }

    private static func mean(_ a: [Pt], _ b: [Pt], shift: Int) -> Double {
        var sum = 0.0
        for i in 0..<points { sum += a[i].distance(to: b[(i + shift) % points]) }
        return sum / Double(points)
    }

    private static let tilts = stride(from: -0.24, through: 0.24, by: 0.08).map { $0 }

    private static func rotate(_ p: [Pt], _ angle: Double) -> [Pt] {
        let c = cos(angle), s = sin(angle)
        return p.map { Pt(x: $0.x * c - $0.y * s, y: $0.x * s + $0.y * c) }
    }

    private static func isClosed(_ p: [Pt]) -> Bool { p[0].distance(to: p[points - 1]) < 0.3 }

    static func normalise(_ raw: [Pt]) -> [Pt]? {
        let src = raw.map { Pt(x: $0.x * aspect, y: $0.y) }
        guard src.count > 1 else { return nil }
        var total = 0.0
        for i in 1..<src.count { total += src[i - 1].distance(to: src[i]) }
        guard total > 0.05 else { return nil }

        let step = total / Double(points - 1)
        var out = [src[0]]
        var walked = 0.0
        for i in 1..<src.count {
            let a = src[i - 1], b = src[i]
            let len = a.distance(to: b)
            guard len > 0 else { continue }
            while out.count < points && walked + len >= step * Double(out.count) {
                let t = (step * Double(out.count) - walked) / len
                out.append(Pt(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
            walked += len
        }
        while out.count < points { out.append(src[src.count - 1]) }

        let xs = out.map { $0.x }, ys = out.map { $0.y }
        let width = xs.max()! - xs.min()!, height = ys.max()! - ys.min()!
        let size = max(width, height)
        guard size > 0 else { return nil }
        // Evens out a stretched drawing, but keeps lines and other thin shapes thin.
        let thin = min(width, height) < size * 0.4
        let sx = thin ? size : width, sy = thin ? size : height
        let cx = xs.reduce(0, +) / Double(points), cy = ys.reduce(0, +) / Double(points)
        return out.map { Pt(x: ($0.x - cx) / sx, y: ($0.y - cy) / sy) }
    }
}

// MARK: - Keyboard shortcuts

struct KeyCombo: Equatable {
    static let shift: UInt64 = 0x20000, control: UInt64 = 0x40000, option: UInt64 = 0x80000, command: UInt64 = 0x100000
    var code: UInt16
    var flags: UInt64

    /// Reads text such as "cmd+shift+k". Letters use US key positions.
    static func parse(_ text: String) -> KeyCombo? {
        let parts = text.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        var flags: UInt64 = 0
        var code: UInt16?
        for part in parts {
            switch part {
            case "cmd", "command", "⌘": flags |= command
            case "shift", "⇧": flags |= shift
            case "opt", "option", "alt", "⌥": flags |= option
            case "ctrl", "control", "⌃": flags |= control
            default:
                guard code == nil, let c = codes[part] else { return nil }
                code = c
            }
        }
        return code.map { KeyCombo(code: $0, flags: flags) }
    }

    static let codes: [String: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12,
        "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23,
        "=": 24, "plus": 24, "9": 25, "7": 26, "-": 27, "minus": 27, "8": 28, "0": 29, "]": 30, "o": 31,
        "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "enter": 36, "l": 37, "j": 38, "'": 39, "k": 40,
        ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50,
        "delete": 51, "backspace": 51, "esc": 53, "escape": 53, "left": 123, "right": 124, "down": 125, "up": 126,
        "home": 115, "end": 119, "pageup": 116, "pagedown": 121, "f1": 122, "f2": 120, "f3": 99, "f4": 118,
        "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
    ]
}
