import Foundation
import NaturalLanguage

/// Supported translation target languages for auto-switching.
public enum TargetLanguage: String, Sendable, CaseIterable {
    case simplifiedChinese = "zh-CN"
    case english = "en"

    public var displayName: String {
        switch self {
        case .simplifiedChinese: return "简体中文"
        case .english: return "英文"
        }
    }

    public var toggled: TargetLanguage {
        switch self {
        case .simplifiedChinese: return .english
        case .english: return .simplifiedChinese
        }
    }
}

/// Detects whether source text should be translated to English or Simplified Chinese.
public enum LanguageDetector {
    /// Determines the automatic target language for the given text.
    /// Chinese text translates to English; other text translates to Simplified Chinese.
    public static func recommendedTarget(for text: String) -> TargetLanguage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .simplifiedChinese
        }

        var cjkCount = 0
        var kanaOrHangulCount = 0
        var latinCount = 0

        for scalar in trimmed.unicodeScalars {
            let value = scalar.value
            switch value {
            // CJK Unified Ideographs & Extension A
            case 0x4E00...0x9FFF, 0x3400...0x4DBF:
                cjkCount += 1
            // Hiragana, Katakana, Hangul Syllables / Jamo
            case 0x3040...0x30FF, 0xAC00...0xD7AF, 0x1100...0x11FF:
                kanaOrHangulCount += 1
            // Basic Latin letters & Latin-1 Supplement letters
            case 0x0041...0x005A, 0x0061...0x007A, 0x00C0...0x024F:
                latinCount += 1
            default:
                break
            }
        }

        // If Japanese kana or Korean hangul is present, translate to Chinese.
        if kanaOrHangulCount > 0 && kanaOrHangulCount >= cjkCount / 3 {
            return .simplifiedChinese
        }

        if cjkCount > 0 && cjkCount >= latinCount {
            return .english
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        if let dominant = recognizer.dominantLanguage,
           dominant == .simplifiedChinese || dominant == .traditionalChinese {
            return .english
        }

        return cjkCount > 0 && latinCount == 0 ? .english : .simplifiedChinese
    }

    /// Best-effort ISO language code detection for providers (like MyMemory) that do not support `auto`.
    public static func detectSourceCode(for text: String, target: TargetLanguage) -> String {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        if let dominant = recognizer.dominantLanguage {
            switch dominant {
            case .simplifiedChinese: return "zh-CN"
            case .traditionalChinese: return "zh-TW"
            case .english: return "en"
            case .japanese: return "ja"
            case .korean: return "ko"
            case .french: return "fr"
            case .german: return "de"
            case .spanish: return "es"
            case .russian: return "ru"
            case .portuguese: return "pt"
            case .italian: return "it"
            default: break
            }
        }
        return target == .english ? "zh-CN" : "en"
    }

    /// Maps an ISO language code returned by the translation API to a readable Chinese label.
    public static func displayName(forCode code: String?) -> String {
        guard let code = code?.lowercased(), !code.isEmpty else {
            return "自动"
        }
        switch code {
        case "zh", "zh-cn", "zh_cn", "zh-hans":
            return "简体中文"
        case "zh-tw", "zh_tw", "zh-hant":
            return "繁体中文"
        case "en":
            return "英文"
        case "ja":
            return "日语"
        case "ko":
            return "韩语"
        case "fr":
            return "法语"
        case "de":
            return "德语"
        case "es":
            return "西班牙语"
        case "ru":
            return "俄语"
        case "pt":
            return "葡萄牙语"
        case "it":
            return "意大利语"
        default:
            return code.uppercased()
        }
    }
}
