import AppKit
import Carbon.HIToolbox
import Foundation
import QuickTranslateCore

/// Registers global triggers across multiple slots (selection & OCR), supporting Carbon combos or double-tap modifiers.
@MainActor
final class HotKeyManager {
    nonisolated(unsafe) private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    nonisolated(unsafe) private var eventHandlerRef: EventHandlerRef?

    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?
    private var doubleTapSlots: [HotkeySlot: NSEvent.ModifierFlags] = [:]
    private var activeModifier: NSEvent.ModifierFlags?
    private var modifierIsDown = false
    private var modifierDownTimestamp: TimeInterval = 0
    private var lastCleanModifierUpTimestamp: TimeInterval?
    private var dirtyWhileModifierDown = false

    private let onTrigger: @MainActor (HotkeySlot) -> Void

    init(onTrigger: @escaping @MainActor (HotkeySlot) -> Void) {
        self.onTrigger = onTrigger
    }

    @discardableResult
    func register(binding: HotkeyBinding, for slot: HotkeySlot) -> Bool {
        unregister(slot: slot)

        switch binding {
        case .doubleTapOption:
            doubleTapSlots[slot] = .option
            ensureDoubleTapMonitors()
            return true
        case .doubleTapControl:
            doubleTapSlots[slot] = .control
            ensureDoubleTapMonitors()
            return true
        case .keyCombo(let keyCode, let modifiers):
            return registerCarbonHotKey(keyCode: keyCode, modifiers: modifiers, slot: slot)
        }
    }

    func unregister(slot: HotkeySlot) {
        if let ref = hotKeyRefs.removeValue(forKey: slot.rawValue) {
            UnregisterEventHotKey(ref)
        }
        doubleTapSlots.removeValue(forKey: slot)
        if doubleTapSlots.isEmpty {
            removeDoubleTapMonitors()
        }
    }

    func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        doubleTapSlots.removeAll()
        removeDoubleTapMonitors()
    }

    private func ensureEventHandler() -> Bool {
        if eventHandlerRef != nil {
            return true
        }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, userData -> OSStatus in
                guard let userData, let eventRef else { return noErr }
                var hotKeyID = EventHotKeyID()
                let paramStatus = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard paramStatus == noErr, let slot = HotkeySlot(rawValue: hotKeyID.id) else {
                    return noErr
                }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    manager.onTrigger(slot)
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )

        return status == noErr
    }

    private func registerCarbonHotKey(keyCode: UInt32, modifiers: UInt32, slot: HotkeySlot) -> Bool {
        guard ensureEventHandler() else {
            return false
        }

        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x5154_524E), id: slot.rawValue)
        let regStatus = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )

        guard regStatus == noErr, let ref else {
            return false
        }
        hotKeyRefs[slot.rawValue] = ref
        return true
    }

    private func ensureDoubleTapMonitors() {
        guard globalFlagsMonitor == nil else { return }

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

    private func removeDoubleTapMonitors() {
        if let globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlagsMonitor)
            self.globalFlagsMonitor = nil
        }
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
            self.localFlagsMonitor = nil
        }
        resetDoubleTapState()
    }

    private func processMonitorEvent(type: NSEvent.EventType, modifierFlags: NSEvent.ModifierFlags) {
        if type == .leftMouseDown || type == .rightMouseDown {
            dirtyWhileModifierDown = true
            lastCleanModifierUpTimestamp = nil
            return
        }

        guard type == .flagsChanged else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let relevant = modifierFlags.intersection([.option, .command, .control, .shift])

        if !modifierIsDown {
            if let matched = doubleTapSlots.first(where: { $0.value == relevant }) {
                if activeModifier != matched.value {
                    lastCleanModifierUpTimestamp = nil
                }
                activeModifier = matched.value
                modifierIsDown = true
                modifierDownTimestamp = now
                dirtyWhileModifierDown = false
            } else if !relevant.isEmpty {
                lastCleanModifierUpTimestamp = nil
            }
            return
        }

        if relevant.isEmpty {
            modifierIsDown = false
            let heldDuration = now - modifierDownTimestamp
            let completedModifier = activeModifier
            if !dirtyWhileModifierDown && heldDuration < 0.32,
               let completedModifier,
               let slot = doubleTapSlots.first(where: { $0.value == completedModifier })?.key {
                if let prevUp = lastCleanModifierUpTimestamp, (now - prevUp) < 0.40 {
                    lastCleanModifierUpTimestamp = nil
                    onTrigger(slot)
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
    }

    private func resetDoubleTapState() {
        activeModifier = nil
        modifierIsDown = false
        modifierDownTimestamp = 0
        lastCleanModifierUpTimestamp = nil
        dirtyWhileModifierDown = false
    }

    deinit {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }
}
