import AppKit
import Carbon.HIToolbox
import Foundation
import QuickTranslateCore

/// Registers global triggers: Carbon key-combo hotkeys or double-tapping a modifier key.
@MainActor
final class HotKeyManager {
    nonisolated(unsafe) private var hotKeyRef: EventHotKeyRef?
    nonisolated(unsafe) private var eventHandlerRef: EventHandlerRef?
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?

    private var activeDoubleTapModifier: NSEvent.ModifierFlags?
    private var modifierIsDown = false
    private var modifierDownTimestamp: TimeInterval = 0
    private var lastCleanModifierUpTimestamp: TimeInterval?
    private var dirtyWhileModifierDown = false

    private let onTrigger: @MainActor () -> Void

    init(onTrigger: @escaping @MainActor () -> Void) {
        self.onTrigger = onTrigger
    }

    @discardableResult
    func register(binding: HotkeyBinding) -> Bool {
        unregister()

        switch binding {
        case .doubleTapOption:
            installDoubleTapMonitors(for: .option)
            return true
        case .doubleTapControl:
            installDoubleTapMonitors(for: .control)
            return true
        case .keyCombo(let keyCode, let modifiers):
            return registerCarbonHotKey(keyCode: keyCode, modifiers: modifiers)
        }
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        if let globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlagsMonitor)
            self.globalFlagsMonitor = nil
        }
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
            self.localFlagsMonitor = nil
        }
        activeDoubleTapModifier = nil
        resetDoubleTapState()
    }

    private func registerCarbonHotKey(keyCode: UInt32, modifiers: UInt32) -> Bool {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())

        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData else { return noErr }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    manager.onTrigger()
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )

        guard handlerStatus == noErr else {
            return false
        }

        let hotKeyID = EventHotKeyID(signature: OSType(0x5154_524E), id: 1) // 'QTRN'
        let regStatus = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        if regStatus != noErr {
            unregister()
            return false
        }
        return true
    }

    private func installDoubleTapMonitors(for modifier: NSEvent.ModifierFlags) {
        activeDoubleTapModifier = modifier
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .leftMouseDown, .rightMouseDown]

        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            let type = event.type
            let flags = event.modifierFlags
            Task { @MainActor [weak self] in
                self?.processMonitorEvent(type: type, modifierFlags: flags)
            }
        }

        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.processMonitorEvent(type: event.type, modifierFlags: event.modifierFlags)
            return event
        }
    }

    private func processMonitorEvent(type: NSEvent.EventType, modifierFlags: NSEvent.ModifierFlags) {
        guard let targetModifier = activeDoubleTapModifier else { return }

        if type == .leftMouseDown || type == .rightMouseDown {
            dirtyWhileModifierDown = true
            lastCleanModifierUpTimestamp = nil
            return
        }

        guard type == .flagsChanged else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let relevant = modifierFlags.intersection([.option, .command, .control, .shift])

        if relevant == targetModifier {
            if !modifierIsDown {
                modifierIsDown = true
                modifierDownTimestamp = now
                dirtyWhileModifierDown = false
            }
        } else if modifierIsDown {
            if relevant.isEmpty {
                modifierIsDown = false
                let heldDuration = now - modifierDownTimestamp
                if !dirtyWhileModifierDown && heldDuration < 0.32 {
                    if let prevUp = lastCleanModifierUpTimestamp, (now - prevUp) < 0.40 {
                        lastCleanModifierUpTimestamp = nil
                        onTrigger()
                    } else {
                        lastCleanModifierUpTimestamp = now
                    }
                } else {
                    lastCleanModifierUpTimestamp = nil
                }
            } else {
                dirtyWhileModifierDown = true
                lastCleanModifierUpTimestamp = nil
            }
        } else if !relevant.isEmpty {
            lastCleanModifierUpTimestamp = nil
        }
    }

    private func resetDoubleTapState() {
        modifierIsDown = false
        modifierDownTimestamp = 0
        lastCleanModifierUpTimestamp = nil
        dirtyWhileModifierDown = false
    }

    deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }
}
