import AppKit
import Carbon.HIToolbox

/// Registers the global ⌥⌘S shortcut via Carbon's hotkey API, which does not
/// require any Accessibility permission. Registration fails if the combo is
/// already taken by another app — the caller surfaces that as an alert.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private var hotKeyRef: EventHotKeyRef?
    private var handler: (() -> Void)?
    private var handlerInstalled = false

    func register(keyCode: UInt32 = UInt32(kVK_ANSI_S),
                  modifiers: UInt32 = UInt32(optionKey | cmdKey),
                  handler: @escaping () -> Void) -> Bool {
        self.handler = handler
        if !handlerInstalled {
            var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                          eventKind: UInt32(kEventHotKeyPressed))
            let callback: EventHandlerUPP = { _, _, userData in
                guard let userData else { return noErr }
                let center = Unmanaged<HotKeyCenter>.fromOpaque(userData).takeUnretainedValue()
                center.handler?()
                return noErr
            }
            let installStatus = InstallEventHandler(GetApplicationEventTarget(), callback, 1,
                                                    &eventType, Unmanaged.passUnretained(self).toOpaque(), nil)
            guard installStatus == noErr else { return false }
            handlerInstalled = true
        }
        let hotKeyID = EventHotKeyID(signature: OSType(0x54_4F_43_4B) /* 'TOCK' */, id: 1)
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        return status == noErr
    }
}
