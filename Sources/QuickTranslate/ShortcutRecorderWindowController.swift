import AppKit
import Carbon.HIToolbox
import QuickTranslateCore
import SwiftUI

private struct ShortcutRecorderView: View {
    let currentBadge: String
    let errorMessage: String?
    let onUseDoubleTapControl: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("自定义全局快捷键")
                .font(.system(size: 14, weight: .semibold))

            Text("请直接按下新的快捷键组合（必须包含 ⌘ / ⌥ / ⌃ / ⇧ 之一，例如 ⌥ + E、⌘ + ⇧ + D）")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Text("等待按键…（当前：\(currentBadge)）")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.vertical, 14)
            .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1.5)
            )

            if let errorMessage, !errorMessage.isEmpty {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
            }

            HStack {
                Button("改用双击 ⌃ 键") {
                    onUseDoubleTapControl()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button("取消") {
                    onCancel()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(16)
        .frame(width: 360)
    }
}

@MainActor
final class ShortcutRecorderWindowController {
    private var window: NSWindow?
    private var keyMonitor: Any?
    private var currentBadge: String = ""
    private var errorMessage: String?
    private var onSelectBinding: ((HotkeyBinding) -> Bool)?

    func show(
        currentBinding: HotkeyBinding,
        onSelectBinding: @escaping (HotkeyBinding) -> Bool
    ) {
        self.currentBadge = currentBinding.shortBadge
        self.errorMessage = nil
        self.onSelectBinding = onSelectBinding

        let win = ensureWindow()
        refreshContent()
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        installKeyMonitor()
    }

    func close() {
        removeKeyMonitor()
        window?.orderOut(nil)
    }

    private func ensureWindow() -> NSWindow {
        if let window {
            return window
        }

        let created = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 360, height: 190),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        created.title = "快捷键设置"
        created.isReleasedWhenClosed = false
        created.level = .floating
        self.window = created
        return created
    }

    private func refreshContent() {
        let view = ShortcutRecorderView(
            currentBadge: currentBadge,
            errorMessage: errorMessage,
            onUseDoubleTapControl: { [weak self] in
                guard let self else { return }
                if self.onSelectBinding?(.doubleTapControl) == true {
                    self.close()
                }
            },
            onCancel: { [weak self] in
                self?.close()
            }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.layoutSubtreeIfNeeded()
        window?.contentView = hosting
        window?.setContentSize(hosting.fittingSize)
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }

            if event.keyCode == 53 { // Esc
                self.close()
                return nil
            }

            let modifiers = Self.carbonModifiers(from: event.modifierFlags)
            guard modifiers != 0 else {
                self.errorMessage = "请至少搭配一个修饰键（⌘ / ⌥ / ⌃ / ⇧）"
                self.refreshContent()
                return nil
            }

            let candidate = HotkeyBinding.keyCombo(keyCode: UInt32(event.keyCode), modifiers: modifiers)
            if self.onSelectBinding?(candidate) == true {
                self.close()
            } else {
                self.errorMessage = "\(candidate.displayTitle) 已被系统或其他应用占用，请换一个"
                self.refreshContent()
            }
            return nil
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }
}
