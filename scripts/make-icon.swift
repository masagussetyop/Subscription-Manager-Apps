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
NSGradient(starting: rgb(0x5B5CF0), ending: rgb(0x1E9BF0))!.draw(in: rounded(NSRect(x: 100, y: 100, width: 824, height: 824), 185), angle: -70)

// Calendar page.
let page = NSRect(x: 252, y: 272, width: 520, height: 480)
NSColor.white.setFill()
rounded(page, 70).fill()
NSGraphicsContext.saveGraphicsState()
rounded(page, 70).addClip()
rgb(0xFF5A52).setFill()
NSRect(x: page.minX, y: page.maxY - 120, width: page.width, height: 120).fill()
NSGraphicsContext.restoreGraphicsState()

// Days.
rgb(0xD5D9E6).setFill()
for row in 0..<3 {
    for column in 0..<4 {
        rounded(NSRect(x: 307 + Double(column) * 112, y: 524 - Double(row) * 92, width: 74, height: 58), 16).fill()
    }
}

// Paid tick.
let badge = NSRect(x: 560, y: 196, width: 280, height: 280)
NSColor.white.setFill()
NSBezierPath(ovalIn: badge.insetBy(dx: -22, dy: -22)).fill()
rgb(0x2FBF5B).setFill()
NSBezierPath(ovalIn: badge).fill()
let tick = NSBezierPath()
tick.move(to: NSPoint(x: 628, y: 338))
tick.line(to: NSPoint(x: 680, y: 286))
tick.line(to: NSPoint(x: 774, y: 388))
tick.lineWidth = 40
tick.lineCapStyle = .round
tick.lineJoinStyle = .round
NSColor.white.setStroke()
tick.stroke()

try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
