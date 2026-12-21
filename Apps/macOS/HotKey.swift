import AppKit
import Carbon.HIToolbox

/// Register only one chord. No keystroke monitoring or Accessibility permission.
@MainActor
enum HotKey {
    static func register() -> Bool {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let handle: EventHandlerUPP = { _, event, _ in
            var id = EventHotKeyID()
            guard let event, GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size,
                nil, &id) == noErr, id.signature == 0x41504C54, id.id == 1
            else { return OSStatus(eventNotHandledErr) }
            Task { @MainActor in (NSApp.delegate as? AppDelegate)?.shortcutPressed() }
            return noErr
        }
        // Both registrations live for the full lifetime of this menu bar process.
        let target = GetApplicationEventTarget()
        guard InstallEventHandler(target, handle, 1, &type, nil, nil) == noErr else { return false }
        var reference: EventHotKeyRef?
        return RegisterEventHotKey(UInt32(kVK_ANSI_A), UInt32(controlKey | optionKey | cmdKey),
            EventHotKeyID(signature: 0x41504C54, id: 1), target, 0, &reference) == noErr
    }
}
