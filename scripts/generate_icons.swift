#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

struct IconSpec {
    let filename: String
    let pixelSize: Int
}

let specs: [IconSpec] = [
    IconSpec(filename: "icon_16x16.png", pixelSize: 16),
    IconSpec(filename: "icon_16x16@2x.png", pixelSize: 32),
    IconSpec(filename: "icon_32x32.png", pixelSize: 32),
    IconSpec(filename: "icon_32x32@2x.png", pixelSize: 64),
    IconSpec(filename: "icon_128x128.png", pixelSize: 128),
    IconSpec(filename: "icon_128x128@2x.png", pixelSize: 256),
    IconSpec(filename: "icon_256x256.png", pixelSize: 256),
    IconSpec(filename: "icon_256x256@2x.png", pixelSize: 512),
    IconSpec(filename: "icon_512x512.png", pixelSize: 512),
    IconSpec(filename: "icon_512x512@2x.png", pixelSize: 1024)
]

func squirclePath(in rect: CGRect, radius: CGFloat) -> CGPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).cgPathCompatible
}

extension NSBezierPath {
    var cgPathCompatible: CGPath {
        let path = CGMutablePath()
        var points = [NSPoint](repeating: .zero, count: 3)
        for index in 0..<elementCount {
            switch element(at: index, associatedPoints: &points) {
            case .moveTo:
                path.move(to: points[0])
            case .lineTo:
                path.addLine(to: points[0])
            case .curveTo, .cubicCurveTo:
                path.addCurve(to: points[2], control1: points[0], control2: points[1])
            case .quadraticCurveTo:
                path.addQuadCurve(to: points[1], control: points[0])
            case .closePath:
                path.closeSubpath()
            @unknown default:
                break
            }
        }
        return path
    }
}

func renderIcon(pixelSize: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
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
    ) else {
        return nil
    }

    rep.size = NSSize(width: pixelSize, height: pixelSize)
    guard let nsContext = NSGraphicsContext(bitmapImageRep: rep) else {
        return nil
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsContext
    let ctx = nsContext.cgContext

    let s = CGFloat(pixelSize) / 1024.0
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.clear(CGRect(x: 0, y: 0, width: CGFloat(pixelSize), height: CGFloat(pixelSize)))

    // macOS HIG icon grid: 824x824 body centered on 1024x1024 canvas.
    let bodyRect = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let bodyRadius = 186 * s
    let bodyPath = squirclePath(in: bodyRect, radius: bodyRadius)

    // Ambient drop shadow under squircle.
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -14 * s),
        blur: 28 * s,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.42)
    )
    ctx.addPath(bodyPath)
    ctx.setFillColor(CGColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Base dark obsidian gradient inside squircle.
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    if let bgGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            CGColor(red: 0.145, green: 0.165, blue: 0.212, alpha: 1.0), // #252A36
            CGColor(red: 0.090, green: 0.102, blue: 0.133, alpha: 1.0), // #171A22
            CGColor(red: 0.059, green: 0.067, blue: 0.090, alpha: 1.0)  // #0F1117
        ] as CFArray,
        locations: [0.0, 0.55, 1.0]
    ) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
            end: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
            options: []
        )
    }

    // Whisper-soft top cool radial sheen.
    if let sheenGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            CGColor(red: 0.45, green: 0.62, blue: 0.92, alpha: 0.11),
            CGColor(red: 0.45, green: 0.62, blue: 0.92, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.drawRadialGradient(
            sheenGradient,
            startCenter: CGPoint(x: 512 * s, y: 860 * s),
            startRadius: 0,
            endCenter: CGPoint(x: 512 * s, y: 760 * s),
            endRadius: 540 * s,
            options: [.drawsBeforeStartLocation]
        )
    }
    ctx.restoreGState()

    // Subtle hairline specular inner border around the squircle.
    ctx.saveGState()
    let borderInset = max(1.0, 2.0 * s)
    let innerRect = bodyRect.insetBy(dx: borderInset / 2, dy: borderInset / 2)
    let innerPath = squirclePath(in: innerRect, radius: bodyRadius - borderInset / 2)
    ctx.addPath(innerPath)
    ctx.setLineWidth(max(1.0, 2.2 * s))
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    if let rimGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.22),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.04)
        ] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.drawLinearGradient(
            rimGradient,
            start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
            end: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // Back tile (upper-left): translucent slate holding "文".
    let backRect = CGRect(x: 248 * s, y: 406 * s, width: 344 * s, height: 344 * s)
    let backRadius = 72 * s
    let backPath = squirclePath(in: backRect, radius: backRadius)

    ctx.saveGState()
    ctx.addPath(backPath)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.065))
    ctx.fillPath()
    ctx.addPath(backPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.15))
    ctx.setLineWidth(max(1.0, 2.5 * s))
    ctx.strokePath()
    ctx.restoreGState()

    // Draw "文" centered subtly in upper-left of back tile so it stays visible above front tile.
    let wenFont = NSFont(name: "PingFangSC-Medium", size: 176 * s) ?? NSFont.systemFont(ofSize: 176 * s, weight: .medium)
    let wenAttr: [NSAttributedString.Key: Any] = [
        .font: wenFont,
        .foregroundColor: NSColor(calibratedRed: 0.67, green: 0.74, blue: 0.86, alpha: 0.92)
    ]
    let wenStr = NSAttributedString(string: "文", attributes: wenAttr)
    let wenSize = wenStr.size()
    wenStr.draw(at: NSPoint(
        x: backRect.minX + 54 * s,
        y: backRect.maxY - wenSize.height - 26 * s
    ))

    // Restrained directional swap accent (minimal arc/arrow at top-right).
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(red: 0.45, green: 0.66, blue: 0.98, alpha: 0.85))
    ctx.setLineWidth(max(1.5, 14 * s))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    let arcPath = CGMutablePath()
    arcPath.move(to: CGPoint(x: 634 * s, y: 696 * s))
    arcPath.addQuadCurve(to: CGPoint(x: 726 * s, y: 604 * s), control: CGPoint(x: 716 * s, y: 694 * s))
    ctx.addPath(arcPath)
    ctx.strokePath()

    // Crisp minimal arrowhead pointing toward front tile.
    let arrowHead = CGMutablePath()
    arrowHead.move(to: CGPoint(x: 702 * s, y: 626 * s))
    arrowHead.addLine(to: CGPoint(x: 726 * s, y: 602 * s))
    arrowHead.addLine(to: CGPoint(x: 750 * s, y: 626 * s))
    ctx.addPath(arrowHead)
    ctx.strokePath()
    ctx.restoreGState()

    // Front tile (lower-right): elevated dark-slate card holding "A".
    let frontRect = CGRect(x: 428 * s, y: 244 * s, width: 356 * s, height: 356 * s)
    let frontRadius = 76 * s
    let frontPath = squirclePath(in: frontRect, radius: frontRadius)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: -6 * s, height: -12 * s),
        blur: 24 * s,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.50)
    )
    ctx.addPath(frontPath)
    ctx.setFillColor(CGColor(red: 0.14, green: 0.17, blue: 0.23, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(frontPath)
    ctx.clip()
    if let cardGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            CGColor(red: 0.200, green: 0.239, blue: 0.322, alpha: 1.0), // #333D52
            CGColor(red: 0.125, green: 0.149, blue: 0.204, alpha: 1.0)  // #202634
        ] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.drawLinearGradient(
            cardGradient,
            start: CGPoint(x: frontRect.midX, y: frontRect.maxY),
            end: CGPoint(x: frontRect.midX, y: frontRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(frontPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22))
    ctx.setLineWidth(max(1.0, 2.5 * s))
    ctx.strokePath()
    ctx.restoreGState()

    // Subtle cool-blue bottom accent bar inside front tile.
    let pillRect = CGRect(x: frontRect.midX - 36 * s, y: frontRect.minY + 38 * s, width: 72 * s, height: max(2.0, 8 * s))
    let pillPath = squirclePath(in: pillRect, radius: 4 * s)
    ctx.saveGState()
    ctx.addPath(pillPath)
    ctx.setFillColor(CGColor(red: 0.45, green: 0.66, blue: 0.98, alpha: 0.85))
    ctx.fillPath()
    ctx.restoreGState()

    // Crisp geometric "A" in warm titanium white.
    let aFont = NSFont.systemFont(ofSize: 204 * s, weight: .semibold)
    let aAttr: [NSAttributedString.Key: Any] = [
        .font: aFont,
        .foregroundColor: NSColor(calibratedRed: 0.96, green: 0.97, blue: 0.99, alpha: 1.0)
    ]
    let aStr = NSAttributedString(string: "A", attributes: aAttr)
    let aSize = aStr.size()
    aStr.draw(at: NSPoint(
        x: frontRect.midX - aSize.width / 2,
        y: frontRect.midY - aSize.height / 2 + 12 * s
    ))

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let scriptDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let projectDir = scriptDir.deletingLastPathComponent()
let assetsDir = projectDir.appendingPathComponent("Assets")
let iconsetDir = assetsDir.appendingPathComponent("AppIcon.iconset")

let fm = FileManager.default
try? fm.removeItem(at: iconsetDir)
try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

for spec in specs {
    guard let data = renderIcon(pixelSize: spec.pixelSize) else {
        fputs("Failed to render \(spec.filename)\n", stderr)
        exit(1)
    }
    try data.write(to: iconsetDir.appendingPathComponent(spec.filename))
}

// Save a preview PNG at Assets/AppIcon-preview.png
if let previewData = renderIcon(pixelSize: 1024) {
    try previewData.write(to: assetsDir.appendingPathComponent("AppIcon-preview.png"))
}

// Convert .iconset -> .icns using iconutil
let icnsURL = assetsDir.appendingPathComponent("AppIcon.icns")
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try process.run()
process.waitUntilExit()

if process.terminationStatus != 0 {
    fputs("iconutil failed with status \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}

print("Generated iconset + \(icnsURL.path)")
