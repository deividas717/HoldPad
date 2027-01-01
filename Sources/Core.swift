// Platform-independent logic: settings model and gesture engine.
import Foundation

struct Pt: Equatable {
    var x: Double
    var y: Double
}

// MARK: - Settings model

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
}

// MARK: - Sliders

/// Left edge of the trackpad is brightness, right edge is volume.
enum Slider: CaseIterable {
    case brightness, volume

    /// Width of each slider, as a share of the trackpad's width.
    static let edgeWidth = 0.12

    /// Point is normalised, with (0, 0) at the bottom left of the trackpad.
    static func at(_ p: Pt) -> Slider? {
        if p.x <= edgeWidth { return .brightness }
        if p.x >= 1 - edgeWidth { return .volume }
        return nil
    }

    var title: String { self == .brightness ? "Brightness" : "Volume" }

    /// SF Symbol for the given level, or for a typical level when it is unknown.
    func symbol(level: Double?) -> String {
        let level = level ?? 0.5
        switch self {
        case .brightness: return level < 0.35 ? "sun.min.fill" : "sun.max.fill"
        case .volume:
            if level <= 0 { return "speaker.slash.fill" }
            return level < 0.34 ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        }
    }
}

// MARK: - Gesture engine

struct Touch: Equatable {
    var id: Int
    var pos: Pt
}

enum PadEvent: Equatable {
    case began(Slider)
    case moved(Slider, Double)
    /// The touch is not a slide: it starts away from the edges, moves sideways, clicks or uses more fingers.
    case handedToSystem
    case ended
}

/// Turns raw finger frames into slider events. One finger moving up or down an edge drives a slider.
struct PadEngine {
    /// `waiting` is a finger that has not moved enough to tell a slide from a click or a pointer move.
    enum State: Equatable { case idle, waiting(Slider), sliding(Slider), system }
    private(set) var state: State = .idle
    private var finger = 0
    private var start = Pt(x: 0, y: 0)
    private var lastY = 0.0

    /// Movement that counts as a slide, as a share of the trackpad's height.
    static let slop = 0.02
    /// Trackpads are wider than tall, so sideways movement is scaled to match.
    static let aspect = 1.55

    mutating func reset() { self = PadEngine() }

    /// Leaves the rest of this touch to macOS.
    mutating func handOver() { state = .system }

    mutating func process(_ touches: [Touch]) -> [PadEvent] {
        if touches.isEmpty {
            defer { reset() }
            return state == .idle ? [] : [.ended]
        }
        if state == .system { return [] }
        guard touches.count == 1, state == .idle || touches[0].id == finger else {
            state = .system
            return [.handedToSystem]
        }
        let p = touches[0].pos
        switch state {
        case .idle:
            guard let slider = Slider.at(p) else {
                state = .system
                return [.handedToSystem]
            }
            finger = touches[0].id
            start = p
            state = .waiting(slider)
            return []
        case .waiting(let slider):
            let across = abs(p.x - start.x) * PadEngine.aspect, along = abs(p.y - start.y)
            guard max(across, along) >= PadEngine.slop else { return [] }
            guard along >= across else {
                state = .system
                return [.handedToSystem]
            }
            lastY = p.y
            state = .sliding(slider)
            return [.began(slider)]
        case .sliding(let slider):
            let delta = p.y - lastY
            lastY = p.y
            return delta == 0 ? [] : [.moved(slider, delta)]
        case .system:
            return []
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
