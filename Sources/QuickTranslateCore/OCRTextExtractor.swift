import CoreGraphics
import Foundation
import Vision

public enum OCRError: Error, LocalizedError, Sendable, Equatable {
    case cancelled
    case captureFailed(String)
    case noTextFound
    case recognitionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .cancelled:
            return "已取消截图"
        case .captureFailed(let message):
            return "截图失败：\(message)"
        case .noTextFound:
            return "未在图片中识别到文字"
        case .recognitionFailed(let message):
            return "文字识别失败：\(message)"
        }
    }
}

/// On-device OCR using Apple's Vision framework for unselectable UI/image text.
public enum OCRTextExtractor {
    public static func recognizeText(in cgImage: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                throw OCRError.recognitionFailed(error.localizedDescription)
            }

            let observations = request.results ?? []
            let lines = observations.compactMap { observation -> String? in
                observation.topCandidates(1).first?.string
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }.filter { !$0.isEmpty }

            let joined = lines.joined(separator: "\n")
            guard !joined.isEmpty else {
                throw OCRError.noTextFound
            }
            return joined
        }.value
    }
}
