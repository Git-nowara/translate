import AppKit
import CoreGraphics
import QuickTranslateCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let translateService = GoogleTranslateService()
    private let toastHUD = ToastHUDController()
    private let recorderController = ShortcutRecorderWindowController()
    private lazy var hotKeyManager = HotKeyManager { [weak self] slot in
        self?.handleHotKeyTriggered(slot: slot)
    }

    private var statusItem: NSStatusItem?
    private var selectionBinding: HotkeyBinding = HotkeyBinding.loadSaved(for: .selection)
    private var ocrBinding: HotkeyBinding = HotkeyBinding.loadSaved(for: .ocr)
    private var outputMode: TranslationOutputMode = TranslationOutputMode.loadSaved()

    private var activeTask: Task<Void, Never>?
    private var badgeResetTask: Task<Void, Never>?
    private var lastTranslation: TranslationResult?

    private var translateSelectionMenuItem: NSMenuItem?
    private var ocrTranslateMenuItem: NSMenuItem?
    private var lastTranslationMenuItem: NSMenuItem?
    private var accessibilityMenuItem: NSMenuItem?
    private var screenRecordingMenuItem: NSMenuItem?
    private var selectionHotkeySubmenu: NSMenu?
    private var ocrHotkeySubmenu: NSMenu?
    private var modeMenuItems: [TranslationOutputMode: NSMenuItem] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusBar()

        var occupied: [String] = []
        if !hotKeyManager.register(binding: selectionBinding, for: .selection) {
            occupied.append("划词 \(selectionBinding.shortBadge)")
        }
        if !hotKeyManager.register(binding: ocrBinding, for: .ocr) {
            occupied.append("截图 \(ocrBinding.shortBadge)")
        }
        if !occupied.isEmpty {
            toastHUD.show(
                icon: "exclamationmark.triangle.fill",
                iconColor: .orange,
                title: "快捷键 \(occupied.joined(separator: "、")) 已被占用",
                detail: "请在菜单栏中更换或自定义其他快捷键",
                durationSeconds: 4.0
            )
        }

        if !SelectedTextReader.isAccessibilityTrusted {
            _ = SelectedTextReader.promptAccessibilityIfNeeded()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager.unregisterAll()
    }

    private func handleHotKeyTriggered(slot: HotkeySlot) {
        switch slot {
        case .selection:
            triggerSelectionCaptureAndTranslate()
        case .ocr:
            triggerScreenOCRCaptureAndTranslate()
        }
    }

    private func triggerSelectionCaptureAndTranslate() {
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
                    detail: "请点开 辅助功能 → 点左下角 + 添加 /Applications/QuickTranslate.app；若文字无法选中，可直接按 \(self.ocrBinding.shortBadge) 截图翻译",
                    durationSeconds: 4.5
                )

            case .emptySelection:
                self.toastHUD.show(
                    icon: "text.cursor",
                    iconColor: .secondary,
                    title: "未检测到选中文字",
                    detail: "请先选中文字按 \(self.selectionBinding.shortBadge)；若文字无法选中，请按 \(self.ocrBinding.shortBadge) 截图识别翻译",
                    durationSeconds: 2.6
                )

            case .captured(let text, let isEditable, let frontmostPID):
                await self.translateAndDeliver(
                    text: text,
                    isEditable: isEditable,
                    frontmostPID: frontmostPID,
                    fromOCR: false
                )
            }
        }
    }

    private func triggerScreenOCRCaptureAndTranslate() {
        activeTask?.cancel()
        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }

            do {
                let extractedText = try await ScreenOCRTranslator.captureRegionAndRecognizeText()
                guard !Task.isCancelled else { return }
                await self.translateAndDeliver(
                    text: extractedText,
                    isEditable: false,
                    frontmostPID: nil,
                    fromOCR: true
                )
            } catch OCRError.cancelled {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self.toastHUD.show(
                    icon: "viewfinder.trianglebadge.exclamationmark",
                    iconColor: .orange,
                    title: "截图识别未完成",
                    detail: error.localizedDescription,
                    durationSeconds: 3.0
                )
            }
        }
    }

    private func triggerClipboardImageOCR() {
        activeTask?.cancel()
        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }

            do {
                let extractedText = try await ScreenOCRTranslator.recognizeClipboardImage()
                guard !Task.isCancelled else { return }
                await self.translateAndDeliver(
                    text: extractedText,
                    isEditable: false,
                    frontmostPID: nil,
                    fromOCR: true
                )
            } catch {
                guard !Task.isCancelled else { return }
                self.toastHUD.show(
                    icon: "photo.badge.exclamationmark",
                    iconColor: .orange,
                    title: "剪贴板图片识别失败",
                    detail: error.localizedDescription,
                    durationSeconds: 2.8
                )
            }
        }
    }

    private func translateAndDeliver(
        text: String,
        isEditable: Bool,
        frontmostPID: pid_t?,
        fromOCR: Bool
    ) async {
        setStatusBadge(" 译…")

        do {
            let result = try await translateService.translate(text: text)
            guard !Task.isCancelled else { return }

            lastTranslation = result
            updateLastTranslationMenuItem()

            let shouldReplace = !fromOCR && (outputMode == .smartReplaceOrCopy) && isEditable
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
            let prefix = fromOCR ? "已识别并复制译文" : "已复制译文"
            toastHUD.show(
                icon: fromOCR ? "text.viewfinder" : "doc.on.clipboard.fill",
                iconColor: .accentColor,
                title: "\(prefix) · \(srcName) → \(result.targetLanguage.displayName)",
                detail: result.translatedText,
                durationSeconds: 3.2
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

    private func applyNewBinding(_ candidate: HotkeyBinding, for slot: HotkeySlot) -> Bool {
        let otherBinding = slot == .selection ? ocrBinding : selectionBinding
        if candidate == otherBinding {
            return false
        }

        let previous = slot == .selection ? selectionBinding : ocrBinding
        guard hotKeyManager.register(binding: candidate, for: slot) else {
            _ = hotKeyManager.register(binding: previous, for: slot)
            return false
        }

        switch slot {
        case .selection:
            selectionBinding = candidate
        case .ocr:
            ocrBinding = candidate
        }
        candidate.save(for: slot)
        refreshHotkeyMenus()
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
            let icon = MenuBarIcon.makeTemplateImage()
            icon.accessibilityDescription = "QuickTranslate"
            button.image = icon
            button.imagePosition = .imageLeading
        }

        let menu = NSMenu()
        menu.delegate = self

        // Keep permission status visible before feature shortcuts so first-run setup is explicit.
        let permissionsRoot = NSMenuItem(title: "系统权限", action: nil, keyEquivalent: "")
        let permissionsMenu = NSMenu()
        let axItem = NSMenuItem(
            title: "",
            action: #selector(openAccessibilitySettings),
            keyEquivalent: ""
        )
        axItem.target = self
        permissionsMenu.addItem(axItem)
        self.accessibilityMenuItem = axItem

        let screenItem = NSMenuItem(
            title: "",
            action: #selector(openScreenRecordingSettings),
            keyEquivalent: ""
        )
        screenItem.target = self
        permissionsMenu.addItem(screenItem)
        self.screenRecordingMenuItem = screenItem
        permissionsRoot.submenu = permissionsMenu
        menu.addItem(permissionsRoot)
        menu.addItem(.separator())
        refreshAccessibilityStatus()

        let translateSelectionItem = NSMenuItem(
            title: "",
            action: #selector(triggerSelectionTranslate),
            keyEquivalent: ""
        )
        translateSelectionItem.target = self
        menu.addItem(translateSelectionItem)
        self.translateSelectionMenuItem = translateSelectionItem

        let ocrItem = NSMenuItem(
            title: "",
            action: #selector(triggerOCRTranslate),
            keyEquivalent: ""
        )
        ocrItem.target = self
        menu.addItem(ocrItem)
        self.ocrTranslateMenuItem = ocrItem

        let clipboardOCRItem = NSMenuItem(
            title: "识别剪贴板图片并翻译",
            action: #selector(triggerClipboardImageTranslate),
            keyEquivalent: ""
        )
        clipboardOCRItem.target = self
        menu.addItem(clipboardOCRItem)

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

        let selectionHotkeyRoot = NSMenuItem(title: "划词快捷键", action: nil, keyEquivalent: "")
        let selSubmenu = NSMenu()
        selectionHotkeyRoot.submenu = selSubmenu
        menu.addItem(selectionHotkeyRoot)
        self.selectionHotkeySubmenu = selSubmenu

        let ocrHotkeyRoot = NSMenuItem(title: "截图翻译快捷键", action: nil, keyEquivalent: "")
        let ocrSubmenu = NSMenu()
        ocrHotkeyRoot.submenu = ocrSubmenu
        menu.addItem(ocrHotkeyRoot)
        self.ocrHotkeySubmenu = ocrSubmenu

        refreshHotkeyMenus()

        menu.addItem(.separator())

        let updateItem = NSMenuItem(title: "检查更新…", action: #selector(checkForUpdates), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)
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

    private func refreshHotkeyMenus() {
        translateSelectionMenuItem?.title = "翻译选中文字（\(selectionBinding.shortBadge)）"
        ocrTranslateMenuItem?.title = "截图识别翻译（\(ocrBinding.shortBadge) · 无法选中时）"
        statusItem?.button?.toolTip = "QuickTranslate（划词：\(selectionBinding.shortBadge) | 截图：\(ocrBinding.shortBadge)）"

        populateHotkeySubmenu(
            selectionHotkeySubmenu,
            presets: HotkeyBinding.presets,
            current: selectionBinding,
            presetAction: #selector(selectSelectionPreset(_:)),
            recordAction: #selector(openSelectionShortcutRecorder)
        )
        populateHotkeySubmenu(
            ocrHotkeySubmenu,
            presets: HotkeyBinding.ocrPresets,
            current: ocrBinding,
            presetAction: #selector(selectOCRPreset(_:)),
            recordAction: #selector(openOCRShortcutRecorder)
        )
    }

    private func populateHotkeySubmenu(
        _ submenu: NSMenu?,
        presets: [(title: String, binding: HotkeyBinding)],
        current: HotkeyBinding,
        presetAction: Selector,
        recordAction: Selector
    ) {
        guard let submenu else { return }
        submenu.removeAllItems()

        var matchedPreset = false
        for (index, entry) in presets.enumerated() {
            let item = NSMenuItem(title: entry.title, action: presetAction, keyEquivalent: "")
            item.target = self
            item.tag = index
            if entry.binding == current {
                item.state = .on
                matchedPreset = true
            }
            submenu.addItem(item)
        }

        if !matchedPreset {
            let customItem = NSMenuItem(
                title: "当前自定义：\(current.displayTitle)",
                action: nil,
                keyEquivalent: ""
            )
            customItem.state = .on
            submenu.addItem(customItem)
        }

        submenu.addItem(.separator())

        let recordItem = NSMenuItem(title: "自定义快捷键…", action: recordAction, keyEquivalent: "")
        recordItem.target = self
        submenu.addItem(recordItem)
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshAccessibilityStatus()
    }

    private func refreshAccessibilityStatus() {
        let trusted = SelectedTextReader.isAccessibilityTrusted
        accessibilityMenuItem?.title = trusted
            ? "辅助功能：已授权 ✓"
            : "辅助功能：未授权（点击设置）"

        let screenRecordingTrusted = CGPreflightScreenCaptureAccess()
        screenRecordingMenuItem?.title = screenRecordingTrusted
            ? "屏幕录制：已授权 ✓"
            : "屏幕录制：未授权（仅截图翻译需要）"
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
        triggerSelectionCaptureAndTranslate()
    }

    @objc private func triggerOCRTranslate() {
        triggerScreenOCRCaptureAndTranslate()
    }

    @objc private func triggerClipboardImageTranslate() {
        triggerClipboardImageOCR()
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

    @objc private func selectSelectionPreset(_ sender: NSMenuItem) {
        let index = sender.tag
        guard HotkeyBinding.presets.indices.contains(index) else { return }
        let candidate = HotkeyBinding.presets[index].binding
        if !applyNewBinding(candidate, for: .selection) {
            showConflictToast(for: candidate)
        }
    }

    @objc private func selectOCRPreset(_ sender: NSMenuItem) {
        let index = sender.tag
        guard HotkeyBinding.ocrPresets.indices.contains(index) else { return }
        let candidate = HotkeyBinding.ocrPresets[index].binding
        if !applyNewBinding(candidate, for: .ocr) {
            showConflictToast(for: candidate)
        }
    }

    @objc private func openSelectionShortcutRecorder() {
        recorderController.show(currentBinding: selectionBinding) { [weak self] candidate in
            self?.applyNewBinding(candidate, for: .selection) ?? false
        }
    }

    @objc private func openOCRShortcutRecorder() {
        recorderController.show(currentBinding: ocrBinding) { [weak self] candidate in
            self?.applyNewBinding(candidate, for: .ocr) ?? false
        }
    }

    private func showConflictToast(for candidate: HotkeyBinding) {
        toastHUD.show(
            icon: "exclamationmark.triangle.fill",
            iconColor: .orange,
            title: "快捷键 \(candidate.shortBadge) 已被占用或冲突",
            detail: "请换一个快捷键或使用「自定义快捷键…」录制",
            durationSeconds: 3.2
        )
    }

    @objc private func openAccessibilitySettings() {
        _ = SelectedTextReader.promptAccessibilityIfNeeded()
        SelectedTextReader.openAccessibilitySettings()
        refreshAccessibilityStatus()
    }

    @objc private func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        refreshAccessibilityStatus()
    }

    @objc private func checkForUpdates() {
        UpdateClient.checkAndInstall()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
