import AppKit
import ApplicationServices
import Foundation

enum SelectionCaptureResult: Sendable {
    case captured(text: String, isEditable: Bool, frontmostPID: pid_t?)
    case emptySelection
    case needsAccessibilityPermission
}

/// Captures selected text from the frontmost macOS app and can replace editable selections in-place.
@MainActor
enum SelectedTextReader {
    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    static func promptAccessibilityIfNeeded() -> Bool {
        let key = "AXTrustedCheckOptionPrompt"
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Captures the currently selected text without requiring the user to press Cmd+C first.
    static func captureSelectedText() async -> SelectionCaptureResult {
        guard isAccessibilityTrusted else {
            return .needsAccessibilityPermission
        }

        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let focusedElement = copyFocusedElement()
        let editable = focusedElement.map { isElementEditable($0) } ?? false

        if let focusedElement,
           let axText = readSelectedTextViaAccessibility(from: focusedElement),
           !axText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .captured(text: axText, isEditable: editable, frontmostPID: frontmostPID)
        }

        if let copied = await readSelectedTextViaSimulatedCopy(),
           !copied.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .captured(text: copied, isEditable: editable, frontmostPID: frontmostPID)
        }

        return .emptySelection
    }

    /// Replaces the current selection in the expected frontmost app via temporary clipboard + Cmd+V,
    /// preserving the user's original clipboard afterwards.
    static func replaceSelection(with text: String, expectedPID: pid_t?) async -> Bool {
        guard isAccessibilityTrusted else { return false }

        if let expectedPID,
           let currentPID = NSWorkspace.shared.frontmostApplication?.processIdentifier,
           currentPID != expectedPID {
            return false
        }

        let pasteboard = NSPasteboard.general
        let savedSnapshot = snapshotPasteboard(pasteboard)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        guard postCommandKey(virtualKey: 0x09) else { // 'v'
            restorePasteboard(pasteboard, snapshot: savedSnapshot)
            return false
        }

        // Wait briefly for the target app to consume the pasteboard before restoring it.
        try? await Task.sleep(nanoseconds: 150_000_000)
        restorePasteboard(pasteboard, snapshot: savedSnapshot)
        return true
    }

    static func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private static func copyFocusedElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedObj: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedObj
        )
        guard status == .success, let focusedObj else {
            return nil
        }
        // swiftlint:disable:next force_cast
        return (focusedObj as! AXUIElement)
    }

    private static func isElementEditable(_ element: AXUIElement) -> Bool {
        // 1. Browsers and Chromium/Electron apps expose AXEditable on editable DOM nodes.
        var editableObj: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, "AXEditable" as CFString, &editableObj) == .success,
           let boolVal = editableObj as? Bool {
            return boolVal
        }

        // 2. Native fields allow setting AXSelectedText directly when editable.
        var selectedSettable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &selectedSettable) == .success,
           selectedSettable.boolValue {
            return true
        }

        // 3. Check role + AXValue settability (avoids treating read-only labels or Terminal output as editable).
        var roleObj: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleObj) == .success,
           let role = roleObj as? String {
            let textInputRoles: Set<String> = [
                kAXTextFieldRole as String,
                kAXTextAreaRole as String,
                kAXComboBoxRole as String
            ]
            if textInputRoles.contains(role) {
                var valueSettable = DarwinBoolean(false)
                if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &valueSettable) == .success {
                    return valueSettable.boolValue
                }
            }
        }

        return false
    }

    private static func readSelectedTextViaAccessibility(from element: AXUIElement) -> String? {
        var selectedObj: CFTypeRef?
        let selStatus = AXUIElementCopyAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            &selectedObj
        )
        guard selStatus == .success, let selected = selectedObj as? String else {
            return nil
        }
        return selected
    }

    private static func readSelectedTextViaSimulatedCopy() async -> String? {
        let pasteboard = NSPasteboard.general
        let savedSnapshot = snapshotPasteboard(pasteboard)
        let initialChangeCount = pasteboard.changeCount

        guard postCommandKey(virtualKey: 0x08) else { // 'c'
            return nil
        }

        // Wait up to ~280ms for the frontmost app to write the selection to the pasteboard.
        var didUpdate = false
        for _ in 0..<14 {
            try? await Task.sleep(nanoseconds: 20_000_000)
            if pasteboard.changeCount != initialChangeCount {
                didUpdate = true
                break
            }
        }

        guard didUpdate else {
            return nil
        }

        let captured = pasteboard.string(forType: .string)

        // Restore the user's previous clipboard contents so capture feels non-destructive.
        try? await Task.sleep(nanoseconds: 30_000_000)
        restorePasteboard(pasteboard, snapshot: savedSnapshot)

        return captured
    }

    private static func postCommandKey(virtualKey: CGKeyCode) -> Bool {
        // Use a private event source and explicit Command mask so physically held hotkey modifiers
        // (such as Option) do not turn Cmd+C / Cmd+V into Cmd+Option+C / Cmd+Option+V.
        guard let source = CGEventSource(stateID: .privateState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: false) else {
            return false
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }

    private static func snapshotPasteboard(_ pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        guard let items = pasteboard.pasteboardItems else { return [] }
        return items.map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            return dict
        }
    }

    private static func restorePasteboard(
        _ pasteboard: NSPasteboard,
        snapshot: [[NSPasteboard.PasteboardType: Data]]
    ) {
        pasteboard.clearContents()
        guard !snapshot.isEmpty else { return }

        let restoredItems: [NSPasteboardItem] = snapshot.map { dict in
            let item = NSPasteboardItem()
            for (type, data) in dict {
                item.setData(data, forType: type)
            }
            return item
        }
        pasteboard.writeObjects(restoredItems)
    }
}
