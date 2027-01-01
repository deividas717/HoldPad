// Everything that talks to macOS: raw touches, volume, brightness, media keys.
import AppKit
import CoreAudio

// MARK: - Raw trackpad touches (private MultitouchSupport framework, loaded at runtime)

private typealias FrameCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

private func loadSymbol<T>(_ library: String, _ name: String, as type: T.Type) -> T? {
    guard let handle = dlopen(library, RTLD_LAZY), let symbol = dlsym(handle, name) else { return nil }
    return unsafeBitCast(symbol, to: type)
}

/// Runs on a private framework thread, so it only copies the data and hops to the main thread.
private let frameCallback: FrameCallback = { device, data, count, _, _ in
    // Size of one touch record, and the offsets of the fields used here.
    let stride = 96, idOffset = 16, stateOffset = 20, xOffset = 32, yOffset = 36
    var touches: [Touch] = []
    if let data = data, count > 0 {
        for i in 0..<Int(count) {
            let t = data + i * stride
            let state = t.load(fromByteOffset: stateOffset, as: Int32.self)
            guard state == 3 || state == 4 else { continue } // finger landing or resting on the surface
            touches.append(Touch(
                id: Int(t.load(fromByteOffset: idOffset, as: Int32.self)),
                pos: Pt(x: Double(t.load(fromByteOffset: xOffset, as: Float.self)),
                        y: Double(t.load(fromByteOffset: yOffset, as: Float.self)))))
        }
    }
    let id = Int(bitPattern: device)
    let frame = touches
    DispatchQueue.main.async {
        MainActor.assumeIsolated { Trackpads.shared.onFrame?(id, frame) }
    }
    return 0
}

@MainActor
final class Trackpads {
    static let shared = Trackpads()
    var onFrame: ((Int, [Touch]) -> Void)?
    private(set) var count = 0

    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias Register = @convention(c) (UnsafeMutableRawPointer, FrameCallback) -> Void
    private typealias Start = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
    private typealias Stop = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias Dimensions = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32

    private static let library = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
    private let createList = loadSymbol(library, "MTDeviceCreateList", as: CreateList.self)
    private let register = loadSymbol(library, "MTRegisterContactFrameCallback", as: Register.self)
    private let unregister = loadSymbol(library, "MTUnregisterContactFrameCallback", as: Register.self)
    private let startDevice = loadSymbol(library, "MTDeviceStart", as: Start.self)
    private let stopDevice = loadSymbol(library, "MTDeviceStop", as: Stop.self)
    private let dimensions = loadSymbol(library, "MTDeviceGetSensorSurfaceDimensions", as: Dimensions.self)

    private var running: [UnsafeMutableRawPointer] = []
    private var lists: [CFArray] = [] // kept alive: the framework may still touch old devices
    private var listed = 0

    private func currentDevices() -> CFArray? { createList?()?.takeRetainedValue() }

    func start() {
        stop()
        guard let list = currentDevices(), let register = register, let startDevice = startDevice else { return }
        lists.append(list)
        listed = CFArrayGetCount(list)
        for i in 0..<listed {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            guard isTrackpad(device) else { continue }
            register(device, frameCallback)
            _ = startDevice(device, 0)
            running.append(device)
        }
        count = running.count
    }

    func stop() {
        for device in running {
            unregister?(device, frameCallback)
            _ = stopDevice?(device)
        }
        running = []
        count = 0
    }

    /// Picks up a Magic Trackpad that was connected or removed.
    func refreshIfChanged() {
        guard let list = currentDevices(), CFArrayGetCount(list) != listed else { return }
        start()
    }

    /// Leaves out the Touch Bar (a thin strip) and Magic Mouse (taller than wide).
    private func isTrackpad(_ device: UnsafeMutableRawPointer) -> Bool {
        guard let dimensions = dimensions else { return true }
        var w: Int32 = 0, h: Int32 = 0
        _ = dimensions(device, &w, &h)
        if w == 0 || h == 0 { return true }
        return w >= h && h > 3000 // hundredths of a millimetre
    }
}

// MARK: - Volume

enum Volume {
    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: 0)
    }

    private static var output: AudioObjectID? {
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var a = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return status == 0 && id != 0 ? id : nil
    }

    private static let mainVolume: AudioObjectPropertySelector = 0x766D_7663 // 'vmvc', the slider in Sound settings

    static func get() -> Double? {
        guard let device = output else { return nil }
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        var a = address(mainVolume, kAudioDevicePropertyScopeOutput)
        return AudioObjectGetPropertyData(device, &a, 0, nil, &size, &value) == 0 ? Double(value) : nil
    }

    static func set(_ level: Double) -> Bool {
        guard let device = output else { return false }
        var value = Float32(min(1, max(0, level)))
        var a = address(mainVolume, kAudioDevicePropertyScopeOutput)
        let ok = AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == 0
        if ok && level > 0 {
            var off = UInt32(0)
            var m = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
            _ = AudioObjectSetPropertyData(device, &m, 0, nil, UInt32(MemoryLayout<UInt32>.size), &off)
        }
        return ok
    }
}

// MARK: - Brightness (private DisplayServices framework, loaded at runtime)

@MainActor
enum Brightness {
    private typealias Getter = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setter = @convention(c) (UInt32, Float) -> Int32
    private static let library = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    private static let getter = loadSymbol(library, "DisplayServicesGetBrightness", as: Getter.self)
    private static let setter = loadSymbol(library, "DisplayServicesSetBrightness", as: Setter.self)

    static func get() -> Double? {
        var value: Float = 0
        guard let getter = getter, getter(CGMainDisplayID(), &value) == 0 else { return nil }
        return Double(value)
    }

    static func set(_ level: Double) -> Bool {
        guard let setter = setter else { return false }
        return setter(CGMainDisplayID(), Float(min(1, max(0, level)))) == 0
    }
}

// MARK: - Media keys

enum Keys {
    enum Media: Int { case volumeUp = 0, volumeDown = 1, brightnessUp = 2, brightnessDown = 3 }

    static func media(_ key: Media) {
        for state in [0xA, 0xB] { // key down, key up
            let event = NSEvent.otherEvent(
                with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                data1: (key.rawValue << 16) | (state << 8), data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
