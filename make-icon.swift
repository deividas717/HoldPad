// Draws the app icon as a PNG: make-icon <size in pixels> <output file>
import AppKit

let size = Int(CommandLine.arguments[1])!
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let context = NSGraphicsContext.current!.cgContext
context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024) // everything below is on a 1024 grid

func rgb(_ hex: Int) -> NSColor {
    NSColor(deviceRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}

// Background
NSGradient(starting: rgb(0x171A24), ending: rgb(0x3B4256))!.draw(in: rounded(100, 100, 824, 824, 185), angle: 90)

/// A slider filled up to `level`, in the same style as the on-screen pad.
func slider(_ x: CGFloat, level: CGFloat, _ bottom: NSColor, _ top: NSColor) {
    let track = rounded(x, 232, 220, 560, 72)
    NSColor.white.withAlphaComponent(0.16).setFill()
    track.fill()
    NSGraphicsContext.saveGraphicsState()
    track.addClip()
    NSGradient(starting: bottom, ending: top)!.draw(in: NSRect(x: x, y: 232, width: 220, height: 560 * level), angle: 90)
    NSGraphicsContext.restoreGraphicsState()
}
slider(252, level: 0.78, rgb(0xFF9F0A), rgb(0xFFD426))
slider(552, level: 0.56, rgb(0x0A6CFF), rgb(0x45B0FF))

NSColor.white.set()

// Sun
let sun = NSPoint(x: 362, y: 342)
NSBezierPath(ovalIn: NSRect(x: sun.x - 31, y: sun.y - 31, width: 62, height: 62)).fill()
for i in 0..<8 {
    let a = CGFloat(i) * .pi / 4
    let ray = NSBezierPath()
    ray.lineWidth = 15
    ray.lineCapStyle = .round
    ray.move(to: NSPoint(x: sun.x + 49 * cos(a), y: sun.y + 49 * sin(a)))
    ray.line(to: NSPoint(x: sun.x + 66 * cos(a), y: sun.y + 66 * sin(a)))
    ray.stroke()
}

// Speaker
let horn = NSBezierPath()
for (i, p) in [(598, 320), (626, 320), (664, 286), (664, 398), (626, 364), (598, 364)].enumerated() {
    let point = NSPoint(x: p.0, y: p.1)
    if i == 0 { horn.move(to: point) } else { horn.line(to: point) }
}
horn.close()
horn.lineWidth = 12
horn.lineJoinStyle = .round
horn.fill()
horn.stroke()
for radius in [30, 60] as [CGFloat] {
    let wave = NSBezierPath()
    wave.appendArc(withCenter: NSPoint(x: 666, y: 342), radius: radius, startAngle: -45, endAngle: 45)
    wave.lineWidth = 15
    wave.lineCapStyle = .round
    wave.stroke()
}

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
