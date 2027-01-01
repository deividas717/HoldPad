// The small picture of the pad shown at the bottom of the screen.
import AppKit

struct PadPicture {
    var layout: Layout
    var activeEdge: Edge?
    var level: Double?
    var button: Int?
    var stroke: [Pt] = []
    var finger: Pt?
    var caption = ""
}

@MainActor
final class Overlay {
    private let view = PadView(frame: NSRect(x: 0, y: 0, width: 300, height: 220))
    private let panel: NSPanel
    private var hideTimer: Timer?
    private var sticky = false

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
        sticky = false
        view.picture = picture
        present()
    }

    /// Changes the caption for the moment before the pad fades.
    func note(_ text: String) {
        sticky = false
        guard panel.isVisible else { return }
        view.picture?.caption = text
        view.needsDisplay = true
    }

    /// Stays up until something else is shown.
    func message(_ text: String) {
        view.picture = PadPicture(layout: Layout(bundleID: nil, name: "", left: .off, right: .off, bottom: .off, buttons: [], shapes: []), caption: text)
        present()
        sticky = true
    }

    func hide(after delay: TimeInterval = 0) {
        hideTimer?.invalidate()
        if sticky && Controller.shared.teachingName != nil { return }
        sticky = false
        if delay == 0 {
            panel.orderOut(nil)
            return
        }
        hideTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
            MainActor.assumeIsolated { Controller.shared.overlay.hide() }
        }
    }

    private func present() {
        hideTimer?.invalidate()
        if !panel.isVisible {
            let mouse = NSEvent.mouseLocation
            let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
            if let area = screen?.visibleFrame {
                panel.setFrameOrigin(NSPoint(x: area.midX - view.frame.width / 2, y: area.minY + 24))
            }
            panel.orderFrontRegardless()
        }
        view.needsDisplay = true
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
        drawSliders(p, pad)
        drawButtons(p, pad)
        drawStroke(p, pad)
        drawCaption(p.caption, height: captionHeight)
    }

    private func fill(_ path: NSBezierPath, _ color: NSColor) {
        color.setFill()
        path.fill()
    }

    private func track(_ edge: Edge, _ pad: NSRect) -> NSRect {
        let inset: CGFloat = 10, thick: CGFloat = 16
        let top = pad.height * CGFloat(Zone.topHeight)
        switch edge {
        case .left: return NSRect(x: pad.minX + inset, y: pad.minY + inset + 8, width: thick, height: pad.height - top - inset * 2 - 8)
        case .right: return NSRect(x: pad.maxX - inset - thick, y: pad.minY + inset + 8, width: thick, height: pad.height - top - inset * 2 - 8)
        case .bottom: return NSRect(x: pad.minX + 44, y: pad.minY + inset, width: pad.width - 88, height: thick)
        }
    }

    private func drawSliders(_ p: PadPicture, _ pad: NSRect) {
        for (edge, role) in [(Edge.left, p.layout.left), (.right, p.layout.right), (.bottom, p.layout.bottom)] where role != .off {
            let rect = track(edge, pad)
            let active = p.activeEdge == edge
            let shape = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
            fill(shape, NSColor.white.withAlphaComponent(active ? 0.28 : 0.12))
            guard active else { continue }
            // Sliders without a level show where the finger is instead.
            let along = edge == .bottom ? p.finger?.x : p.finger?.y
            let share = CGFloat(min(1, max(0, p.level ?? along ?? 0)))
            var bar = rect
            if edge == .bottom { bar.size.width = rect.width * share } else { bar.size.height = rect.height * share }
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            fill(NSBezierPath(rect: bar), .controlAccentColor)
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    private func drawButtons(_ p: PadPicture, _ pad: NSRect) {
        let count = p.layout.buttons.count
        guard count > 0 else { return }
        let height = pad.height * CGFloat(Zone.topHeight)
        let width = (pad.width - 16) / CGFloat(count)
        for (i, action) in p.layout.buttons.enumerated() {
            let rect = NSRect(x: pad.minX + 8 + CGFloat(i) * width + 2, y: pad.maxY - height - 4, width: width - 4, height: height - 4)
            let color = p.button == i ? NSColor.controlAccentColor : NSColor.white.withAlphaComponent(0.12)
            fill(NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9), color)
            let style = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
            guard let icon = NSImage(systemSymbolName: action.kind.symbol, accessibilityDescription: action.kind.title)?
                .withSymbolConfiguration(style) else { continue }
            icon.draw(in: NSRect(x: rect.midX - icon.size.width / 2, y: rect.midY - icon.size.height / 2,
                                 width: icon.size.width, height: icon.size.height))
        }
    }

    private func drawStroke(_ p: PadPicture, _ pad: NSRect) {
        guard p.stroke.count > 1 else { return }
        let path = NSBezierPath()
        path.lineWidth = 5
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        for (i, point) in p.stroke.enumerated() {
            let at = NSPoint(x: pad.minX + CGFloat(point.x) * pad.width, y: pad.minY + CGFloat(point.y) * pad.height)
            if i == 0 { path.move(to: at) } else { path.line(to: at) }
        }
        NSColor.controlAccentColor.setStroke()
        path.stroke()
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
