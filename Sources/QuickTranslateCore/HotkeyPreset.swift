import Carbon.HIToolbox
import Foundation

/// Identifies which global action a hotkey slot triggers.
public enum HotkeySlot: UInt32, Sendable, CaseIterable {
    case selection = 1
    case ocr = 2
}

/// Represents a global trigger binding: double-tap modifier or a Carbon key combination.
public enum HotkeyBinding: Codable, Equatable, Sendable {
    case doubleTapOption
    case doubleTapControl
    case keyCombo(keyCode: UInt32, modifiers: UInt32)

    public var shortBadge: String {
        switch self {
        case .doubleTapOption:
            return "双击 ⌥"
        case .doubleTapControl:
            return "双击 ⌃"
        case .keyCombo(let keyCode, let modifiers):
            return Self.formatBadge(keyCode: keyCode, modifiers: modifiers)
        }
    }

    public var displayTitle: String {
        switch self {
        case .doubleTapOption:
            return "双击 ⌥ 键（连按两次 Option）"
        case .doubleTapControl:
            return "双击 ⌃ 键（连按两次 Control）"
        case .keyCombo(let keyCode, let modifiers):
            return Self.formatSpaced(keyCode: keyCode, modifiers: modifiers)
        }
    }

    public static let defaultBinding: HotkeyBinding = .keyCombo(
        keyCode: UInt32(kVK_ANSI_E),
        modifiers: UInt32(optionKey)
    )

    public static let defaultOCRBinding: HotkeyBinding = .keyCombo(
        keyCode: UInt32(kVK_ANSI_R),
        modifiers: UInt32(optionKey)
    )

    public static let presets: [(title: String, binding: HotkeyBinding)] = [
        ("⌥ + E（默认）", .keyCombo(keyCode: UInt32(kVK_ANSI_E), modifiers: UInt32(optionKey))),
        ("双击 ⌃ 键（连按两次 Control）", .doubleTapControl),
        ("⌥ + D", .keyCombo(keyCode: UInt32(kVK_ANSI_D), modifiers: UInt32(optionKey))),
        ("⌥ + S", .keyCombo(keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(optionKey))),
        ("⌥ + T", .keyCombo(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(optionKey))),
        ("⌃ + ⌥ + T", .keyCombo(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(controlKey | optionKey))),
        ("⌘ + ⇧ + E", .keyCombo(keyCode: UInt32(kVK_ANSI_E), modifiers: UInt32(cmdKey | shiftKey))),
        ("双击 ⌥ 键（连按两次 Option）", .doubleTapOption)
    ]

    public static let ocrPresets: [(title: String, binding: HotkeyBinding)] = [
        ("⌥ + R（默认）", .keyCombo(keyCode: UInt32(kVK_ANSI_R), modifiers: UInt32(optionKey))),
        ("⌥ + F", .keyCombo(keyCode: UInt32(kVK_ANSI_F), modifiers: UInt32(optionKey))),
        ("⌃ + ⌥ + R", .keyCombo(keyCode: UInt32(kVK_ANSI_R), modifiers: UInt32(controlKey | optionKey))),
        ("⌘ + ⇧ + R", .keyCombo(keyCode: UInt32(kVK_ANSI_R), modifiers: UInt32(cmdKey | shiftKey)))
    ]

    public static let userDefaultsKey = "QuickTranslate.HotkeyBinding.v4"
    public static let ocrUserDefaultsKey = "QuickTranslate.OCRHotkeyBinding.v1"

    public static func loadSaved(for slot: HotkeySlot = .selection) -> HotkeyBinding {
        let key = slot == .selection ? userDefaultsKey : ocrUserDefaultsKey
        let fallback = slot == .selection ? defaultBinding : defaultOCRBinding
        guard let data = UserDefaults.standard.data(forKey: key),
              let binding = try? JSONDecoder().decode(HotkeyBinding.self, from: data) else {
            return fallback
        }
        return binding
    }

    public func save(for slot: HotkeySlot = .selection) {
        let key = slot == .selection ? Self.userDefaultsKey : Self.ocrUserDefaultsKey
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    public static func formatBadge(keyCode: UInt32, modifiers: UInt32) -> String {
        modifierSymbols(modifiers).joined() + keyDisplayName(keyCode)
    }

    public static func formatSpaced(keyCode: UInt32, modifiers: UInt32) -> String {
        let parts = modifierSymbols(modifiers) + [keyDisplayName(keyCode)]
        return parts.joined(separator: " + ")
    }

    private static func modifierSymbols(_ modifiers: UInt32) -> [String] {
        var symbols: [String] = []
        if (modifiers & UInt32(controlKey)) != 0 { symbols.append("⌃") }
        if (modifiers & UInt32(optionKey)) != 0 { symbols.append("⌥") }
        if (modifiers & UInt32(shiftKey)) != 0 { symbols.append("⇧") }
        if (modifiers & UInt32(cmdKey)) != 0 { symbols.append("⌘") }
        return symbols
    }

    public static func keyDisplayName(_ keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_Space: return "Space"
        case kVK_Return: return "Return"
        case kVK_Tab: return "Tab"
        case kVK_ANSI_Grave: return "`"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_ANSI_Backslash: return "\\"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default: return "Key(\(keyCode))"
        }
    }
}

/// Output behavior after translating selected text.
public enum TranslationOutputMode: String, CaseIterable, Sendable, Identifiable {
    case smartReplaceOrCopy = "smart_replace_or_copy"
    case copyOnly = "copy_only"

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .smartReplaceOrCopy:
            return "原地替换选中文字（不可编辑时自动复制）"
        case .copyOnly:
            return "仅复制译文到剪贴板"
        }
    }

    public static let userDefaultsKey = "QuickTranslate.OutputMode.v1"

    public static func loadSaved() -> TranslationOutputMode {
        guard let raw = UserDefaults.standard.string(forKey: userDefaultsKey),
              let mode = TranslationOutputMode(rawValue: raw) else {
            return .smartReplaceOrCopy
        }
        return mode
    }

    public func save() {
        UserDefaults.standard.set(rawValue, forKey: Self.userDefaultsKey)
    }
}
