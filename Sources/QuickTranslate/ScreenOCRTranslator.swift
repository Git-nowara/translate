import AppKit
import CoreGraphics
import Foundation
import ImageIO
import QuickTranslateCore

/// Captures an interactive screen region or clipboard image and extracts text via Apple Vision OCR.
@MainActor
enum ScreenOCRTranslator {
    static func captureRegionAndRecognizeText() async throws -> String {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("quicktranslate-ocr-\(UUID().uuidString).png")
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let exitCode = try await runInteractiveScreenCapture(to: tempURL)

        // Pressing Esc in screencapture returns non-zero and creates no file.
        if !FileManager.default.fileExists(atPath: tempURL.path) {
            if exitCode == 0 {
                throw OCRError.captureFailed("未生成截图文件")
            }
            throw OCRError.cancelled
        }

        guard let source = CGImageSourceCreateWithURL(tempURL as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw OCRError.captureFailed("无法读取截图内容（请确认已允许屏幕录制权限）")
        }

        return try await OCRTextExtractor.recognizeText(in: cgImage)
    }

    static func recognizeClipboardImage() async throws -> String {
        guard let image = NSImage(pasteboard: .general) else {
            throw OCRError.captureFailed("剪贴板中没有图片")
        }

        var rect = CGRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            throw OCRError.captureFailed("无法解析剪贴板图片")
        }

        return try await OCRTextExtractor.recognizeText(in: cgImage)
    }

    private static func runInteractiveScreenCapture(to outputURL: URL) async throws -> Int32 {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-s", "-x", outputURL.path]

            process.terminationHandler = { finished in
                continuation.resume(returning: finished.terminationStatus)
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: OCRError.captureFailed(error.localizedDescription))
            }
        }
    }
}
