import AppKit
import Carbon.HIToolbox
import Foundation

public struct HotKeyCombo: Codable, Hashable, Equatable, Sendable {
    public let keyCode: UInt32
    public let carbonModifiers: UInt32

    public init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers & HotKeyCombo.supportedCarbonMask
    }

    public static let supportedCarbonMask: UInt32 = UInt32(cmdKey | optionKey | controlKey | shiftKey)

    public static let defaultToggleBuiltin = HotKeyCombo(
        keyCode: UInt32(kVK_ANSI_B),
        carbonModifiers: UInt32(controlKey | optionKey | cmdKey)
    )

    public static let defaultToggleExternal = HotKeyCombo(
        keyCode: UInt32(kVK_ANSI_E),
        carbonModifiers: UInt32(controlKey | optionKey | cmdKey)
    )

    public static let defaultCyclePowerMode = HotKeyCombo(
        keyCode: UInt32(kVK_ANSI_D),
        carbonModifiers: UInt32(controlKey | optionKey | cmdKey)
    )

    public static let defaultEnableAllDisplays = HotKeyCombo(
        keyCode: UInt32(kVK_ANSI_R),
        carbonModifiers: UInt32(controlKey | optionKey | cmdKey)
    )

    public var hasRequiredModifier: Bool {
        (carbonModifiers & UInt32(cmdKey | optionKey | controlKey)) != 0
    }

    public var displayString: String {
        var result = ""
        if (carbonModifiers & UInt32(controlKey)) != 0 { result += "⌃" }
        if (carbonModifiers & UInt32(optionKey)) != 0 { result += "⌥" }
        if (carbonModifiers & UInt32(shiftKey)) != 0 { result += "⇧" }
        if (carbonModifiers & UInt32(cmdKey)) != 0 { result += "⌘" }
        result += Self.keyName(for: keyCode)
        return result
    }

    public static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mask: UInt32 = 0
        if flags.contains(.control) { mask |= UInt32(controlKey) }
        if flags.contains(.option) { mask |= UInt32(optionKey) }
        if flags.contains(.shift) { mask |= UInt32(shiftKey) }
        if flags.contains(.command) { mask |= UInt32(cmdKey) }
        return mask
    }

    public static func keyName(for keyCode: UInt32) -> String {
        keyCodeNames[Int(keyCode)] ?? "Key \(keyCode)"
    }

    private static let keyCodeNames: [Int: String] = [
        kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D",
        kVK_ANSI_E: "E", kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H",
        kVK_ANSI_I: "I", kVK_ANSI_J: "J", kVK_ANSI_K: "K", kVK_ANSI_L: "L",
        kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O", kVK_ANSI_P: "P",
        kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
        kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X",
        kVK_ANSI_Y: "Y", kVK_ANSI_Z: "Z",
        kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3",
        kVK_ANSI_4: "4", kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7",
        kVK_ANSI_8: "8", kVK_ANSI_9: "9",
        kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[",
        kVK_ANSI_RightBracket: "]", kVK_ANSI_Backslash: "\\", kVK_ANSI_Semicolon: ";",
        kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".",
        kVK_ANSI_Slash: "/", kVK_ANSI_Grave: "`",
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Escape: "⎋",
        kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4",
        kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16",
        kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20"
    ]
}

public enum HotKeyAction: Codable, Hashable, Sendable {
    case toggleBuiltin
    case toggleExternal
    case cyclePowerMode
    case enableAllDisplays
    case toggleSpecificDisplay(stableKey: String)

    public var storageKey: String {
        switch self {
        case .toggleBuiltin:
            return "toggleBuiltin"
        case .toggleExternal:
            return "toggleExternal"
        case .cyclePowerMode:
            return "cyclePowerMode"
        case .enableAllDisplays:
            return "enableAllDisplays"
        case .toggleSpecificDisplay(let stableKey):
            return "display:\(stableKey)"
        }
    }

    public static func fromStorageKey(_ key: String) -> HotKeyAction? {
        switch key {
        case "toggleBuiltin": return .toggleBuiltin
        case "toggleExternal": return .toggleExternal
        case "cyclePowerMode": return .cyclePowerMode
        case "enableAllDisplays": return .enableAllDisplays
        default:
            if key.hasPrefix("display:") {
                let stableKey = String(key.dropFirst("display:".count))
                guard !stableKey.isEmpty else { return nil }
                return .toggleSpecificDisplay(stableKey: stableKey)
            }
            return nil
        }
    }

    public var defaultCombo: HotKeyCombo? {
        switch self {
        case .toggleBuiltin: return .defaultToggleBuiltin
        case .toggleExternal: return .defaultToggleExternal
        case .cyclePowerMode: return .defaultCyclePowerMode
        case .enableAllDisplays: return .defaultEnableAllDisplays
        case .toggleSpecificDisplay: return nil
        }
    }
}
