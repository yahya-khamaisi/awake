import AppKit
import Carbon.HIToolbox

/// A recorded key combination, stored with Carbon modifier flags for `RegisterEventHotKey`.
struct Shortcut: Codable, Equatable {
    var keyCode: Int
    var carbonModifiers: Int
    var display: String

    static let lucidDefault = Shortcut(keyCode: kVK_ANSI_L, carbonModifiers: cmdKey | controlKey, display: "⌃⌘L")

    init(keyCode: Int, carbonModifiers: Int, display: String) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
        self.display = display
    }

    init(event: NSEvent) {
        let flags = event.modifierFlags
        var carbon = 0
        var symbols = ""
        if flags.contains(.control) { carbon |= controlKey; symbols += "⌃" }
        if flags.contains(.option) { carbon |= optionKey; symbols += "⌥" }
        if flags.contains(.shift) { carbon |= shiftKey; symbols += "⇧" }
        if flags.contains(.command) { carbon |= cmdKey; symbols += "⌘" }
        keyCode = Int(event.keyCode)
        carbonModifiers = carbon
        display = symbols + (event.charactersIgnoringModifiers ?? "?").uppercased()
    }
}

/// Global hotkey via Carbon, which needs no permission.
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void
    private let id: UInt32

    /// Each hotkey needs its own `id`; every handler sees every press and passes on the others.
    init(_ shortcut: Shortcut, id: UInt32, action: @escaping () -> Void) {
        let keyCode = shortcut.keyCode
        let modifiers = shortcut.carbonModifiers
        self.action = action
        self.id = id
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            let me = Unmanaged<HotKey>.fromOpaque(userData!).takeUnretainedValue()
            var pressed = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            guard pressed.id == me.id else { return OSStatus(eventNotHandledErr) }
            me.action()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers),
                            EventHotKeyID(signature: OSType(0x4C55_4344), id: id),
                            GetApplicationEventTarget(), 0, &ref)
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
