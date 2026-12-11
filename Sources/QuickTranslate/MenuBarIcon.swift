import AppKit

/// Uses the approved cat photograph without drawing or stylizing the cats.
@MainActor
enum MenuBarIcon {
    static func makeTemplateImage() -> NSImage {
        let imageURL = Bundle.main.resourceURL?.appendingPathComponent("AppIcon-source.jpg")
            ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Assets/AppIcon-source.jpg")
        guard let source = NSImage(contentsOf: imageURL) else {
            let fallback = NSImage(systemSymbolName: "character.book.closed", accessibilityDescription: "QuickTranslate")
                ?? NSImage(size: NSSize(width: 18, height: 18))
            return fallback
        }
        let canvas = NSImage(size: NSSize(width: 18, height: 18))
        canvas.lockFocus()
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: 18, height: 18).fill()
        let ratio = min(18 / source.size.width, 18 / source.size.height)
        let size = NSSize(width: source.size.width * ratio, height: source.size.height * ratio)
        source.draw(in: NSRect(x: (18-size.width)/2, y: (18-size.height)/2, width: size.width, height: size.height),
                    from: NSRect(origin: .zero, size: source.size), operation: .sourceOver, fraction: 1)
        canvas.unlockFocus()
        canvas.isTemplate = false
        return canvas
    }
}
