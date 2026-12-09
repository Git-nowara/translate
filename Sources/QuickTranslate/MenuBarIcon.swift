import AppKit

/// Draws a restrained monochrome template icon for the macOS menu bar matching the app icon motif.
@MainActor
enum MenuBarIcon {
    static func makeTemplateImage() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            // Back tile (upper-left)
            let backRect = NSRect(x: 1.5, y: 6.2, width: 9.2, height: 9.2)
            let backPath = NSBezierPath(roundedRect: backRect, xRadius: 2.2, yRadius: 2.2)
            backPath.lineWidth = 1.25
            backPath.stroke()

            // Minimal "文"-inspired glyph hint inside back tile
            let wenCross = NSBezierPath()
            wenCross.lineWidth = 1.15
            wenCross.lineCapStyle = .round
            wenCross.move(to: NSPoint(x: 3.7, y: 12.6))
            wenCross.line(to: NSPoint(x: 7.7, y: 12.6))
            wenCross.move(to: NSPoint(x: 5.7, y: 13.8))
            wenCross.line(to: NSPoint(x: 5.7, y: 12.6))
            wenCross.move(to: NSPoint(x: 4.3, y: 12.3))
            wenCross.line(to: NSPoint(x: 6.8, y: 9.3))
            wenCross.move(to: NSPoint(x: 6.9, y: 12.3))
            wenCross.line(to: NSPoint(x: 4.2, y: 9.3))
            wenCross.stroke()

            // Clear cutout behind front tile so overlapping edges stay crisp
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.compositingOperation = .clear
            let cutoutRect = NSRect(x: 6.8, y: 1.8, width: 10.2, height: 10.2)
            NSBezierPath(roundedRect: cutoutRect, xRadius: 2.6, yRadius: 2.6).fill()
            NSGraphicsContext.restoreGraphicsState()

            // Front tile (lower-right) with crisp "A" cutout
            let frontRect = NSRect(x: 7.6, y: 2.3, width: 9.0, height: 9.0)
            let frontPath = NSBezierPath(roundedRect: frontRect, xRadius: 2.2, yRadius: 2.2)
            frontPath.fill()

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.compositingOperation = .clear
            let aPath = NSBezierPath()
            aPath.lineWidth = 1.25
            aPath.lineCapStyle = .round
            aPath.lineJoinStyle = .round
            aPath.move(to: NSPoint(x: 10.3, y: 4.4))
            aPath.line(to: NSPoint(x: 12.1, y: 9.1))
            aPath.line(to: NSPoint(x: 13.9, y: 4.4))
            aPath.move(to: NSPoint(x: 10.9, y: 5.9))
            aPath.line(to: NSPoint(x: 13.3, y: 5.9))
            aPath.stroke()
            NSGraphicsContext.restoreGraphicsState()

            return true
        }
        image.isTemplate = true
        return image
    }
}
