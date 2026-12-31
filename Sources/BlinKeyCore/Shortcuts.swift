import Foundation

public struct KeyShortcut: Codable, Equatable, Sendable {
    public static let controlMask: UInt32 = 1 << 12
    public static let optionMask: UInt32 = 1 << 11
    public static let shiftMask: UInt32 = 1 << 9
    public static let commandMask: UInt32 = 1 << 8

    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public var hasPrimaryModifier: Bool {
        let primary = Self.controlMask | Self.optionMask | Self.commandMask
        return (modifiers & primary) != 0
    }

    public var displayString: String {
        var result = ""
        if (modifiers & Self.controlMask) != 0 { result += "⌃" }
        if (modifiers & Self.optionMask) != 0 { result += "⌥" }
        if (modifiers & Self.shiftMask) != 0 { result += "⇧" }
        if (modifiers & Self.commandMask) != 0 { result += "⌘" }
        result += Self.keyName(for: keyCode)
        return result
    }

    private static func keyName(for code: UInt32) -> String {
        let table: [UInt32: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
            23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩",
            37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
            44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space", 50: "`",
            96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
            103: "F11", 105: "F13", 107: "F14", 109: "F10", 111: "F12",
            113: "F15", 118: "F4", 120: "F2", 122: "F1",
            123: "←", 124: "→", 125: "↓", 126: "↑",
        ]
        return table[code] ?? "Key \(code)"
    }
}

public enum ShortcutAction: String, Codable, CaseIterable, Sendable {
    case shush
    case toggleCompanion
    case toggleUnreadApps

    public var title: String {
        switch self {
        case .shush: return "Shush current blinking"
        case .toggleCompanion: return "Pop companion out / hide"
        case .toggleUnreadApps: return "Show unread apps"
        }
    }

    public var hotKeyID: UInt32 {
        switch self {
        case .shush: return 1
        case .toggleCompanion: return 2
        case .toggleUnreadApps: return 3
        }
    }
}

public struct ShortcutBindings: Codable, Equatable, Sendable {
    public var shush: KeyShortcut?
    public var toggleCompanion: KeyShortcut?
    public var toggleUnreadApps: KeyShortcut?

    public init(shush: KeyShortcut? = nil, toggleCompanion: KeyShortcut? = nil, toggleUnreadApps: KeyShortcut? = nil) {
        self.shush = shush
        self.toggleCompanion = toggleCompanion
        self.toggleUnreadApps = toggleUnreadApps
    }

    public subscript(action: ShortcutAction) -> KeyShortcut? {
        get {
            switch action {
            case .shush: return shush
            case .toggleCompanion: return toggleCompanion
            case .toggleUnreadApps: return toggleUnreadApps
            }
        }
        set {
            switch action {
            case .shush: shush = newValue
            case .toggleCompanion: toggleCompanion = newValue
            case .toggleUnreadApps: toggleUnreadApps = newValue
            }
        }
    }
}
