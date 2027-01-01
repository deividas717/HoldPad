// The small picture of the pad shown at the bottom of the screen.
import AppKit

struct PadPicture {
    var active: Slider
    var level: Double
    /// False when macOS does not report the level, so no percentage is shown.
    var levelIsKnown = true
}

@MainActor
final class Overlay {
    private let view = PadView(frame: NSRect(x: 0, y: 0, width: 240, height: 180))
    private let panel: NSPanel
    private var hideTimer: Timer?

    init() {
        panel = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = view
    }

    func show(_ picture: PadPicture) {
        hideTimer?.invalidate()
        view.picture = picture
        view.needsDisplay = true
        guard !panel.isVisible else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.midX - view.frame.width / 2, y: area.minY + 24))
        }
        panel.orderFrontRegardless()
    }

    func hide(after delay: TimeInterval = 0) {
        hideTimer?.invalidate()
        if delay == 0 {
            panel.orderOut(nil)
            return
        }
        hideTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
            MainActor.assumeIsolated { Controller.shared.overlay.hide() }
        }
    }
}

@MainActor
final class PadView: NSView {
    var picture: PadPicture?

    override func draw(_ dirtyRect: NSRect) {
        guard let p = picture else { return }
        let captionHeight: CGFloat = 30
        let pad = NSRect(x: 0, y: captionHeight, width: bounds.width, height: bounds.height - captionHeight)
        fill(NSBezierPath(roundedRect: pad, xRadius: 18, yRadius: 18), NSColor.black.withAlphaComponent(0.72))
        for slider in Slider.allCases { draw(slider, p, pad) }
        if p.levelIsKnown { drawPercent(p.level, in: pad) }
        drawCaption(p.active.title, height: captionHeight)
    }

    private func fill(_ path: NSBezierPath, _ color: NSColor) {
        color.setFill()
        path.fill()
    }

    private func draw(_ slider: Slider, _ p: PadPicture, _ pad: NSRect) {
        let inset: CGFloat = 12, width: CGFloat = 34
        let x = slider == .brightness ? pad.minX + inset : pad.maxX - inset - width
        let rect = NSRect(x: x, y: pad.minY + inset, width: width, height: pad.height - inset * 2)
        let active = p.active == slider
        let track = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
        fill(track, NSColor.white.withAlphaComponent(active ? 0.28 : 0.12))
        if active {
            var bar = rect
            bar.size.height = rect.height * CGFloat(min(1, max(0, p.level)))
            NSGraphicsContext.saveGraphicsState()
            track.addClip()
            fill(NSBezierPath(rect: bar), .controlAccentColor)
            NSGraphicsContext.restoreGraphicsState()
        }
        drawIcon(slider.symbol(level: active ? p.level : nil), slider.title, at: NSPoint(x: rect.midX, y: rect.minY + 18),
                 NSColor.white.withAlphaComponent(active ? 1 : 0.6))
    }

    private func drawIcon(_ symbol: String, _ title: String, at center: NSPoint, _ color: NSColor) {
        let style = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(style) else { return }
        icon.draw(in: NSRect(x: center.x - icon.size.width / 2, y: center.y - icon.size.height / 2,
                             width: icon.size.width, height: icon.size.height))
    }

    private func drawPercent(_ level: Double, in pad: NSRect) {
        let string = NSAttributedString(string: "\(Int((level * 100).rounded()))%", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 34, weight: .semibold), .foregroundColor: NSColor.white,
        ])
        let size = string.size()
        string.draw(at: NSPoint(x: pad.midX - size.width / 2, y: pad.midY - size.height / 2))
    }

    private func drawCaption(_ text: String, height: CGFloat) {
        guard !text.isEmpty else { return }
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white,
        ])
        let size = string.size()
        let width = min(bounds.width, size.width + 24)
        fill(NSBezierPath(roundedRect: NSRect(x: (bounds.width - width) / 2, y: 0, width: width, height: height - 6), xRadius: 12, yRadius: 12),
             NSColor.black.withAlphaComponent(0.72))
        string.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (height - 6 - size.height) / 2))
    }
}
