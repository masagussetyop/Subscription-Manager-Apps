import AppKit

/// The app icon as an outline. A template image, so the menu bar tints it for light and dark.
let menuBarIcon: NSImage = {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        let tile = NSBezierPath(roundedRect: NSRect(x: 1.25, y: 1.25, width: 15.5, height: 15.5), xRadius: 4.5, yRadius: 4.5)
        let lines = NSBezierPath()
        // Top edges of the two stacked cards, slanting opposite ways.
        lines.move(to: NSPoint(x: 1.25, y: 12.6))
        lines.line(to: NSPoint(x: 16.75, y: 11.3))
        lines.move(to: NSPoint(x: 1.25, y: 7.4))
        lines.line(to: NSPoint(x: 16.75, y: 8.7))
        // Paid tick.
        lines.move(to: NSPoint(x: 4.4, y: 4.9))
        lines.line(to: NSPoint(x: 6, y: 3.5))
        lines.line(to: NSPoint(x: 8.8, y: 6))
        NSColor.black.setStroke()
        for path in [tile, lines] {
            path.lineWidth = 1.3
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Subscription Manager"
    return image
}()
