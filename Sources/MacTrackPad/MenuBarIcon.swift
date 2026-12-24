import AppKit

extension NSImage {
    /// Template menu-bar glyph matching the app icon: trackpad outline with corner dots and edge strips.
    static func trackpadGlyph(enabled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { _ in
            NSColor.black.withAlphaComponent(enabled ? 1 : 0.45).set()
            let pad = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 2.75, width: 16.5, height: 10.5), xRadius: 2.5, yRadius: 2.5)
            pad.lineWidth = 1.5
            pad.stroke()
            guard enabled else { return true }
            for (x, y) in [(4.5, 5.5), (15.5, 5.5), (4.5, 10.5), (15.5, 10.5)] {
                NSBezierPath(ovalIn: NSRect(x: x - 1.25, y: y - 1.25, width: 2.5, height: 2.5)).fill()
            }
            for r in [NSRect(x: 7.5, y: 10, width: 5, height: 1), NSRect(x: 7.5, y: 5, width: 5, height: 1),
                      NSRect(x: 15, y: 7.25, width: 1, height: 1.5)] {
                NSBezierPath(roundedRect: r, xRadius: 0.5, yRadius: 0.5).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
