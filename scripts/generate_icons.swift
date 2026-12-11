#!/usr/bin/env swift
import AppKit
import Foundation

// The approved icon is a real-photo composition. Never redraw, crop, or stylize
// the cats here; this script only resizes the canonical artwork for Apple icons.
struct IconSpec {
    let filename: String
    let pixelSize: Int
}

let specs: [IconSpec] = [
    .init(filename: "icon_16x16.png", pixelSize: 16),
    .init(filename: "icon_16x16@2x.png", pixelSize: 32),
    .init(filename: "icon_32x32.png", pixelSize: 32),
    .init(filename: "icon_32x32@2x.png", pixelSize: 64),
    .init(filename: "icon_128x128.png", pixelSize: 128),
    .init(filename: "icon_128x128@2x.png", pixelSize: 256),
    .init(filename: "icon_256x256.png", pixelSize: 256),
    .init(filename: "icon_256x256@2x.png", pixelSize: 512),
    .init(filename: "icon_512x512.png", pixelSize: 512),
    .init(filename: "icon_512x512@2x.png", pixelSize: 1024)
]

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let projectDir = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let assetsDir = projectDir.appendingPathComponent("Assets", isDirectory: true)
let sourceURL = assetsDir.appendingPathComponent("AppIcon-source.jpg")
let iconsetDir = assetsDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let previewURL = assetsDir.appendingPathComponent("AppIcon-preview.png")
let icnsURL = assetsDir.appendingPathComponent("AppIcon.icns")

guard let sourceImage = NSImage(contentsOf: sourceURL) else {
    fputs("Missing approved icon source: \(sourceURL.path)\n", stderr)
    exit(1)
}

func render(_ pixelSize: Int) -> Data? {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }

    bitmap.size = NSSize(width: pixelSize, height: pixelSize)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    // Square app icons must not stretch the portrait source. Keep the full
    // two-cat composition visible and letterbox only with the same near-black
    // tone as the source photo's background.
    NSColor(calibratedWhite: 0.015, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize).fill()
    let scale = min(
        CGFloat(pixelSize) / sourceImage.size.width,
        CGFloat(pixelSize) / sourceImage.size.height
    )
    let drawSize = NSSize(width: sourceImage.size.width * scale, height: sourceImage.size.height * scale)
    let drawRect = NSRect(
        x: (CGFloat(pixelSize) - drawSize.width) / 2,
        y: (CGFloat(pixelSize) - drawSize.height) / 2,
        width: drawSize.width,
        height: drawSize.height
    )
    sourceImage.draw(
        in: drawRect,
        from: NSRect(origin: .zero, size: sourceImage.size),
        operation: .copy,
        fraction: 1.0
    )
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])
}

let fileManager = FileManager.default
try? fileManager.removeItem(at: iconsetDir)
try fileManager.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

for spec in specs {
    guard let data = render(spec.pixelSize) else {
        fputs("Failed to render \(spec.filename)\n", stderr)
        exit(1)
    }
    try data.write(to: iconsetDir.appendingPathComponent(spec.filename))
}

guard let previewData = render(1024) else { fatalError("Failed to render 1024px preview") }
try previewData.write(to: previewURL)

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    fputs("iconutil failed with status \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}
print("Generated all QuickTranslate Apple icon sizes from the approved photo artwork.")
