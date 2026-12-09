import AppKit
import QuickTranslateCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let translateService = GoogleTranslateService()
    private let toastHUD = ToastHUDController()
    private let recorderController = ShortcutRecorderWindowController()
    private lazy var hotKeyManager = HotKeyManager { [weak self] in
        self?.handleHotKeyTriggered()
    }

    private var statusItem: NSStatusItem?
    private var currentBinding: HotkeyBinding = HotkeyBinding.loadSaved()
    private var outputMode: TranslationOutputMode = TranslationOutputMode.loadSaved()

    private var activeTask: Task<Void, Never>?
    private var badgeResetTask: Task<Void, Never>?
    private var lastTranslation: TranslationResult?

    private var translateSelectionMenuItem: NSMenuItem?
    private var lastTranslationMenuItem: NSMenuItem?
    private var accessibilityMenuItem: NSMenuItem?
    private var hotkeySubmenu: NSMenu?
    private var modeMenuItems: [TranslationOutputMode: NSMenuItem] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusBar()

        if !hotKeyManager.register(binding: currentBinding) {
            toastHUD.show(
                icon: "exclamationmark.triangle.fill",
                iconColor: .orange,
                title: "快捷键 \(currentBinding.shortBadge) 已被占用",
                detail: "请在菜单栏 → 全局快捷键中更换其他组合键或改用“双击 ⌥ 键”",
                durationSeconds: 4.0
            )
        }

        if !SelectedTextReader.isAccessibilityTrusted {
            _ = SelectedTextReader.promptAccessibilityIfNeeded()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager.unregister()
    }

    private func handleHotKeyTriggered() {
        activeTask?.cancel()
        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }

            let capture = await SelectedTextReader.captureSelectedText()
            self.refreshAccessibilityStatus()

            switch capture {
            case .needsAccessibilityPermission:
                _ = SelectedTextReader.promptAccessibilityIfNeeded()
                self.toastHUD.show(
                    icon: "hand.raised.circle.fill",
                    iconColor: .orange,
                    title: "需要「辅助功能」权限",
                    detail: "请在 系统设置 → 隐私与安全性 → 辅助功能 中开启 QuickTranslate",
                    durationSeconds: 3.5
                )

            case .emptySelection:
                self.toastHUD.show(
                    icon: "text.cursor",
                    iconColor: .secondary,
                    title: "未检测到选中文字",
                    detail: "请先用鼠标选中要翻译的文字，再使用「\(self.currentBinding.shortBadge)」",
                    durationSeconds: 2.0
                )

            case .captured(let text, let isEditable, let frontmostPID):
                await self.translateAndDeliver(
                    text: text,
                    isEditable: isEditable,
                    frontmostPID: frontmostPID
                )
            }
        }
    }

    private func translateAndDeliver(
        text: String,
        isEditable: Bool,
        frontmostPID: pid_t?
    ) async {
        setStatusBadge(" 译…")

        do {
            let result = try await translateService.translate(text: text)
            guard !Task.isCancelled else { return }

            lastTranslation = result
            updateLastTranslationMenuItem()

            let shouldReplace = (outputMode == .smartReplaceOrCopy) && isEditable
            if shouldReplace {
                let replaced = await SelectedTextReader.replaceSelection(
                    with: result.translatedText,
                    expectedPID: frontmostPID
                )
                if replaced {
                    flashStatusBadge(" ✓")
                    return
                }
            }

            SelectedTextReader.copyToClipboard(result.translatedText)
            setStatusBadge(nil)
            let srcName = LanguageDetector.displayName(forCode: result.detectedSourceLanguage)
            toastHUD.show(
                icon: "doc.on.clipboard.fill",
                iconColor: .accentColor,
                title: "已复制译文 · \(srcName) → \(result.targetLanguage.displayName)",
                detail: result.translatedText,
                durationSeconds: 2.8
            )
        } catch {
            guard !Task.isCancelled else { return }
            setStatusBadge(nil)
            toastHUD.show(
                icon: "exclamationmark.triangle.fill",
                iconColor: .red,
                title: "翻译失败",
                detail: error.localizedDescription,
                durationSeconds: 2.8
            )
        }
    }

    private func applyNewBinding(_ candidate: HotkeyBinding) -> Bool {
        let previous = currentBinding
        guard hotKeyManager.register(binding: candidate) else {
            _ = hotKeyManager.register(binding: previous)
            return false
        }
        currentBinding = candidate
        candidate.save()
        refreshHotkeyMenu()
        return true
    }

    private func setStatusBadge(_ text: String?) {
        badgeResetTask?.cancel()
        statusItem?.button?.title = text ?? ""
    }

    private func flashStatusBadge(_ text: String) {
        badgeResetTask?.cancel()
        statusItem?.button?.title = text
        badgeResetTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard !Task.isCancelled else { return }
            self?.statusItem?.button?.title = ""
        }
    }

    private func setupStatusBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "character.book.closed",
                accessibilityDescription: "QuickTranslate"
            )
            button.imagePosition = .imageLeading
            button.toolTip = "QuickTranslate（划词触发：\(currentBinding.shortBadge)）"
        }

        let menu = NSMenu()

        let translateSelectionItem = NSMenuItem(
            title: "翻译选中文字（\(currentBinding.shortBadge)）",
            action: #selector(triggerSelectionTranslate),
            keyEquivalent: ""
        )
        translateSelectionItem.target = self
        menu.addItem(translateSelectionItem)
        self.translateSelectionMenuItem = translateSelectionItem

        let lastItem = NSMenuItem(
            title: "最近译文：暂无",
            action: #selector(copyLastTranslation),
            keyEquivalent: ""
        )
        lastItem.target = self
        lastItem.isEnabled = false
        menu.addItem(lastItem)
        self.lastTranslationMenuItem = lastItem

        menu.addItem(.separator())

        let modeRootItem = NSMenuItem(title: "翻译输出方式", action: nil, keyEquivalent: "")
        let modeSubmenu = NSMenu()
        for mode in TranslationOutputMode.allCases {
            let modeItem = NSMenuItem(
                title: mode.displayTitle,
                action: #selector(selectOutputMode(_:)),
                keyEquivalent: ""
            )
            modeItem.target = self
            modeItem.representedObject = mode.rawValue
            modeItem.state = mode == outputMode ? .on : .off
            modeSubmenu.addItem(modeItem)
            modeMenuItems[mode] = modeItem
        }
        modeRootItem.submenu = modeSubmenu
        menu.addItem(modeRootItem)

        let hotkeyRootItem = NSMenuItem(title: "全局快捷键", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        hotkeyRootItem.submenu = submenu
        menu.addItem(hotkeyRootItem)
        self.hotkeySubmenu = submenu
        refreshHotkeyMenu()

        let axItem = NSMenuItem(
            title: "",
            action: #selector(openAccessibilitySettings),
            keyEquivalent: ""
        )
        axItem.target = self
        menu.addItem(axItem)
        self.accessibilityMenuItem = axItem
        refreshAccessibilityStatus()

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "退出 QuickTranslate",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        self.statusItem = item
    }

    private func refreshHotkeyMenu() {
        translateSelectionMenuItem?.title = "翻译选中文字（\(currentBinding.shortBadge)）"
        statusItem?.button?.toolTip = "QuickTranslate（划词触发：\(currentBinding.shortBadge)）"

        guard let submenu = hotkeySubmenu else { return }
        submenu.removeAllItems()

        var matchedPreset = false
        for (index, entry) in HotkeyBinding.presets.enumerated() {
            let item = NSMenuItem(
                title: entry.title,
                action: #selector(selectPresetBinding(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = index
            if entry.binding == currentBinding {
                item.state = .on
                matchedPreset = true
            }
            submenu.addItem(item)
        }

        if !matchedPreset {
            let customItem = NSMenuItem(
                title: "当前自定义：\(currentBinding.displayTitle)",
                action: nil,
                keyEquivalent: ""
            )
            customItem.state = .on
            submenu.addItem(customItem)
        }

        submenu.addItem(.separator())

        let recordItem = NSMenuItem(
            title: "自定义快捷键…",
            action: #selector(openShortcutRecorder),
            keyEquivalent: ""
        )
        recordItem.target = self
        submenu.addItem(recordItem)
    }

    private func refreshAccessibilityStatus() {
        let trusted = SelectedTextReader.isAccessibilityTrusted
        accessibilityMenuItem?.title = trusted
            ? "辅助功能权限：已授权 ✓"
            : "辅助功能权限：未授权（点击设置）"
    }

    private func updateLastTranslationMenuItem() {
        guard let lastTranslation else {
            lastTranslationMenuItem?.title = "最近译文：暂无"
            lastTranslationMenuItem?.isEnabled = false
            return
        }
        let collapsed = lastTranslation.translatedText
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let preview = collapsed.count > 26 ? String(collapsed.prefix(26)) + "…" : collapsed
        lastTranslationMenuItem?.title = "复制最近译文：\(preview)"
        lastTranslationMenuItem?.isEnabled = true
    }

    @objc private func triggerSelectionTranslate() {
        handleHotKeyTriggered()
    }

    @objc private func copyLastTranslation() {
        guard let text = lastTranslation?.translatedText else { return }
        SelectedTextReader.copyToClipboard(text)
        toastHUD.show(
            icon: "doc.on.clipboard.fill",
            iconColor: .accentColor,
            title: "已重新复制最近译文",
            detail: text,
            durationSeconds: 2.0
        )
    }

    @objc private func selectOutputMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = TranslationOutputMode(rawValue: raw) else {
            return
        }
        outputMode = mode
        mode.save()
        for (itemMode, menuItem) in modeMenuItems {
            menuItem.state = itemMode == mode ? .on : .off
        }
    }

    @objc private func selectPresetBinding(_ sender: NSMenuItem) {
        let index = sender.tag
        guard HotkeyBinding.presets.indices.contains(index) else { return }
        let candidate = HotkeyBinding.presets[index].binding
        if !applyNewBinding(candidate) {
            toastHUD.show(
                icon: "exclamationmark.triangle.fill",
                iconColor: .orange,
                title: "快捷键 \(candidate.shortBadge) 已被占用",
                detail: "请试试其他快捷键、自定义快捷键，或使用「双击 ⌥ 键」",
                durationSeconds: 3.2
            )
        }
    }

    @objc private func openShortcutRecorder() {
        recorderController.show(currentBinding: currentBinding) { [weak self] candidate in
            self?.applyNewBinding(candidate) ?? false
        }
    }

    @objc private func openAccessibilitySettings() {
        _ = SelectedTextReader.promptAccessibilityIfNeeded()
        SelectedTextReader.openAccessibilitySettings()
        refreshAccessibilityStatus()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
