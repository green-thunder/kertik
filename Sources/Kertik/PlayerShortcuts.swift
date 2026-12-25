import Carbon.HIToolbox

/// ⌃⌥⌘ with J, K and L: previous, play or pause, next, in whatever app the user is.
/// While switched off the keys belong to other apps again. They are never taken for sole use,
/// so another app that has asked macOS for the same keys still gets them.
@MainActor final class PlayerShortcuts {
    static let name = "⌃⌥⌘ J K L"
    private static let keys: [(code: Int, command: NowPlaying.Command)] = [(kVK_ANSI_J, .previous), (kVK_ANSI_K, .toggle), (kVK_ANSI_L, .next)]
    // Static, because the C callback cannot hold on to anything.
    private static var onPress: (NowPlaying.Command) -> Void = { _ in }
    private var registered: [EventHotKeyRef] = []

    init(onPress: @escaping (NowPlaying.Command) -> Void) {
        Self.onPress = onPress
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard let command = NowPlaying.Command(rawValue: Int(id.id)) else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { PlayerShortcuts.onPress(command) }
            return noErr
        }, 1, &pressed, nil, nil)
    }

    var isOn: Bool {
        get { !registered.isEmpty }
        set {
            guard newValue != isOn else { return }
            registered.forEach { UnregisterEventHotKey($0) }
            registered = !newValue ? [] : Self.keys.compactMap { key in
                var hotKey: EventHotKeyRef?
                let id = EventHotKeyID(signature: 0x4B52_544B, id: UInt32(key.command.rawValue)) // "KRTK"
                RegisterEventHotKey(UInt32(key.code), UInt32(controlKey | optionKey | cmdKey), id, GetApplicationEventTarget(), 0, &hotKey)
                return hotKey
            }
        }
    }
}
