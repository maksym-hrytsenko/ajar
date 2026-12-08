import AppKit
import Carbon.HIToolbox

/// A global shortcut stored as a virtual key code and Carbon modifier flags.
struct HotKey: Equatable {
    var keyCode: Int
    var modifiers: Int

    static let standard = HotKey(keyCode: kVK_ANSI_L, modifiers: controlKey | optionKey | cmdKey)

    init(keyCode: Int, modifiers: Int) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Nil unless the event has Command, Control or Option: anything less would hijack ordinary typing.
    init?(event: NSEvent) {
        let flags = event.modifierFlags
        guard !flags.intersection([.command, .control, .option]).isEmpty else { return nil }
        keyCode = Int(event.keyCode)
        modifiers = (flags.contains(.command) ? cmdKey : 0) | (flags.contains(.option) ? optionKey : 0)
            | (flags.contains(.control) ? controlKey : 0) | (flags.contains(.shift) ? shiftKey : 0)
    }

    var title: String {
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return symbols.filter { modifiers & $0.0 != 0 }.map(\.1).joined() + keyName
    }

    private var keyName: String {
        let special = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_LeftArrow: "←",
            kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3",
            kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
            kVK_F11: "F11", kVK_F12: "F12",
        ]
        if let name = special[keyCode] { return name }
        // The Latin layout gives the same letter whatever input language is active.
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return "#\(keyCode)" }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        data.withUnsafeBytes { buffer in
            guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return }
            UCKeyTranslate(
                layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters)
        }
        let name = String(utf16CodeUnits: characters, count: length).uppercased()
        return name.isEmpty ? "#\(keyCode)" : name
    }
}

/// Registers one global hotkey through Carbon, which needs no Accessibility permission.
@MainActor
final class HotKeyCenter {
    var action: (() -> Void)?
    private var registered: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// Returns false when the shortcut cannot be registered, for example because another app owns it.
    func register(_ hotKey: HotKey?) -> Bool {
        if let registered { UnregisterEventHotKey(registered) }
        registered = nil
        guard let hotKey else { return true }
        installHandler()
        let id = EventHotKeyID(signature: OSType(0x416A_6172), id: 1)
        let status = RegisterEventHotKey(
            UInt32(hotKey.keyCode), UInt32(hotKey.modifiers), id, GetApplicationEventTarget(), 0, &registered)
        return status == noErr
    }

    private func installHandler() {
        guard handler == nil else { return }
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return noErr }
            let center = Unmanaged<HotKeyCenter>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { center.action?() }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}
