// Draws the app icon: `swift scripts/make-icon.swift out.png`, then see make-icon.sh.
import AppKit

let size = 1024.0
let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                             samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                             bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)

func rgb(_ hex: Int) -> NSColor {
    NSColor(red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255,
            blue: Double(hex & 0xff) / 255, alpha: 1)
}

func rounded(_ rect: NSRect, _ radius: Double) -> NSBezierPath { NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius) }

// Apple's icon grid: an 824pt tile centred on the 1024pt canvas.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
rounded(tile, 220).addClip()
rgb(0xF6F7F8).setFill()
tile.fill()

/// A card filling the tile up to a slanted top edge; `left` and `right` are its height on each side.
func card(left: Double, right: Double, color: Int) {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: tile.minX, y: tile.minY))
    path.appendArc(from: NSPoint(x: tile.minX, y: tile.minY + left), to: NSPoint(x: tile.maxX, y: tile.minY + right), radius: 175)
    path.appendArc(from: NSPoint(x: tile.maxX, y: tile.minY + right), to: NSPoint(x: tile.maxX, y: tile.minY), radius: 175)
    path.line(to: NSPoint(x: tile.maxX, y: tile.minY))
    path.close()
    rgb(color).setFill()
    path.fill()
}

card(left: 670, right: 600, color: 0x5890FF)
card(left: 360, right: 430, color: 0x4267B2)

// Paid tick on the front card.
let tick = NSBezierPath()
tick.move(to: NSPoint(x: 223, y: 277))
tick.line(to: NSPoint(x: 294, y: 207))
tick.line(to: NSPoint(x: 433, y: 346))
tick.lineWidth = 48
tick.lineCapStyle = .round
tick.lineJoinStyle = .miter
NSColor.white.setStroke()
tick.stroke()

try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
