import Carbon

// Only register the exact chords in use. The paste chord is temporary.
@MainActor
final class Shortcuts {
    enum Chord: UInt32 {
        case history = 1, stack, paste, historyAlternate

        var key: UInt32 { UInt32(self == .stack ? kVK_ANSI_C : kVK_ANSI_V) }
        var modifiers: UInt32 { UInt32(self == .paste ? cmdKey : (self == .historyAlternate ? cmdKey | shiftKey | optionKey : cmdKey | shiftKey)) }
    }

    private var keys: [Chord: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private var actions: [Chord: () -> Void] = [:]
    private var held: Set<Chord> = []

    init() {
        var types = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let target = GetApplicationEventTarget()
        InstallEventHandler(target, { _, event, context in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                    EventParamType(typeEventHotKeyID), nil,
                                    MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  id.signature == 0x70737374 else { return OSStatus(eventNotHandledErr) }
            return MainActor.assumeIsolated {
                let shortcuts = Unmanaged<Shortcuts>.fromOpaque(context).takeUnretainedValue()
                guard let chord = Chord(rawValue: id.id), let action = shortcuts.actions[chord]
                else { return OSStatus(eventNotHandledErr) }
                if GetEventKind(event) == UInt32(kEventHotKeyReleased) {
                    shortcuts.held.remove(chord)
                } else if shortcuts.held.insert(chord).inserted {
                    action()
                }
                return noErr
            }
        }, types.count, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    func registered(_ chord: Chord) -> Bool { keys[chord] != nil }

    func register(_ chord: Chord, action: @escaping () -> Void) {
        var key: EventHotKeyRef?
        guard handler != nil, !registered(chord),
              RegisterEventHotKey(chord.key, chord.modifiers,
                                  EventHotKeyID(signature: 0x70737374, id: chord.rawValue),
                                  GetApplicationEventTarget(), 0, &key) == noErr else { return }
        keys[chord] = key
        actions[chord] = action
    }

    func unregister(_ chord: Chord) {
        if let key = keys.removeValue(forKey: chord) { UnregisterEventHotKey(key) }
        actions[chord] = nil
        held.remove(chord)
    }

    deinit {
        for key in keys.values { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}
