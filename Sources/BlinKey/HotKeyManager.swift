import AppKit
import BlinKeyCore
import Carbon.HIToolbox

extension KeyShortcut {
    static func from(event: NSEvent) -> KeyShortcut? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var carbon: UInt32 = 0
        if flags.contains(.control) { carbon |= Self.controlMask }
        if flags.contains(.option) { carbon |= Self.optionMask }
        if flags.contains(.shift) { carbon |= Self.shiftMask }
        if flags.contains(.command) { carbon |= Self.commandMask }
        let shortcut = KeyShortcut(keyCode: UInt32(event.keyCode), modifiers: carbon)
        return shortcut.hasPrimaryModifier ? shortcut : nil
    }
}

@MainActor
final class HotKeyManager {
    private static let signature: OSType = 0x424C4B59

    var onTrigger: ((ShortcutAction) -> Void)?
    private var handlerRef: EventHandlerRef?
    private var hotKeyRefs: [ShortcutAction: EventHotKeyRef] = [:]

    func start() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr, hotKeyID.signature == HotKeyManager.signature else {
                    return OSStatus(eventNotHandledErr)
                }
                let id = hotKeyID.id
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    guard let action = ShortcutAction.allCases.first(where: { $0.hotKeyID == id }) else { return }
                    manager.onTrigger?(action)
                }
                return noErr
            },
            1,
            &spec,
            refcon,
            &handlerRef
        )
    }

    /// Returns an error message if any shortcut couldn't be registered (e.g. already taken by another app).
    @discardableResult
    func apply(_ bindings: ShortcutBindings) -> String? {
        unregisterAll()
        start()
        var failures: [String] = []
        for action in ShortcutAction.allCases {
            guard let shortcut = bindings[action] else { continue }
            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: Self.signature, id: action.hotKeyID)
            let status = RegisterEventHotKey(
                shortcut.keyCode,
                shortcut.modifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotKeyRefs[action] = ref
            } else {
                failures.append("\(shortcut.displayString) for “\(action.title)”")
            }
        }
        guard !failures.isEmpty else { return nil }
        return "Couldn't register shortcut: " + failures.joined(separator: ", ") + ". It may already be in use."
    }

    func stop() {
        unregisterAll()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
    }

    private func unregisterAll() {
        for ref in hotKeyRefs.values {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }
}
