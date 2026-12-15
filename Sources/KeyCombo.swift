import Cocoa
import Carbon.HIToolbox

struct KeyCapItem: Identifiable, Equatable {
    enum Kind: Equatable {
        case control
        case option
        case shift
        case command
        case regularKey(UInt16)
    }

    let id: String
    let symbol: String
    let label: String
    let kind: Kind
}

struct UnlockCombo: Codable, Equatable {
    var useControl: Bool
    var useOption: Bool
    var useShift: Bool
    var useCommand: Bool
    var keyCodes: [UInt16]

    /// Default unlock combo: Control + Option + U (opposite sides of keyboard, safe while wiping)
    static let defaultCombo = UnlockCombo(
        useControl: true,
        useOption: true,
        useShift: false,
        useCommand: false,
        keyCodes: [UInt16(kVK_ANSI_U)] // 32 = 'U'
    )

    private static let storageKey = "CleanLock.UnlockCombo.v1"

    var modifierCount: Int {
        (useControl ? 1 : 0) +
        (useOption ? 1 : 0) +
        (useShift ? 1 : 0) +
        (useCommand ? 1 : 0)
    }

    var totalKeyCount: Int {
        modifierCount + keyCodes.count
    }

    var isValid: Bool {
        totalKeyCount >= 2 && totalKeyCount <= 4
    }

    var requiredEventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        if useControl { flags.insert(.maskControl) }
        if useOption { flags.insert(.maskAlternate) }
        if useShift { flags.insert(.maskShift) }
        if useCommand { flags.insert(.maskCommand) }
        return flags
    }

    var requiredKeyCodeSet: Set<UInt16> {
        Set(keyCodes)
    }

    var items: [KeyCapItem] {
        var result: [KeyCapItem] = []
        if useControl {
            result.append(KeyCapItem(id: "mod_ctrl", symbol: "⌃", label: "Control", kind: .control))
        }
        if useOption {
            result.append(KeyCapItem(id: "mod_opt", symbol: "⌥", label: "Option", kind: .option))
        }
        if useShift {
            result.append(KeyCapItem(id: "mod_shift", symbol: "⇧", label: "Shift", kind: .shift))
        }
        if useCommand {
            result.append(KeyCapItem(id: "mod_cmd", symbol: "⌘", label: "Command", kind: .command))
        }
        for code in keyCodes.sorted() {
            let name = KeyCodeMapper.displayName(for: code)
            result.append(KeyCapItem(id: "key_\(code)", symbol: name, label: "", kind: .regularKey(code)))
        }
        return result
    }

    func isItemPressed(_ item: KeyCapItem, activeFlags: CGEventFlags, pressedKeys: Set<UInt16>) -> Bool {
        switch item.kind {
        case .control:
            return activeFlags.contains(.maskControl)
        case .option:
            return activeFlags.contains(.maskAlternate)
        case .shift:
            return activeFlags.contains(.maskShift)
        case .command:
            return activeFlags.contains(.maskCommand)
        case .regularKey(let code):
            return pressedKeys.contains(code)
        }
    }

    func matches(activeFlags: CGEventFlags, pressedKeys: Set<UInt16>) -> Bool {
        let relevantMask: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
        let normalizedFlags = activeFlags.intersection(relevantMask)
        return normalizedFlags == requiredEventFlags && pressedKeys == requiredKeyCodeSet
    }

    var summaryText: String {
        items.map { item in
            item.label.isEmpty ? item.symbol : "\(item.symbol) \(item.label)"
        }.joined(separator: " + ")
    }

    static func load() -> UnlockCombo {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(UnlockCombo.self, from: data),
              decoded.isValid else {
            return .defaultCombo
        }
        return decoded
    }

    func save() {
        guard isValid, let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}

enum KeyCodeMapper {
    static let modifierKeyCodes: Set<UInt16> = [
        UInt16(kVK_Command),
        UInt16(kVK_RightCommand),
        UInt16(kVK_Shift),
        UInt16(kVK_RightShift),
        UInt16(kVK_Option),
        UInt16(kVK_RightOption),
        UInt16(kVK_Control),
        UInt16(kVK_RightControl),
        UInt16(kVK_CapsLock),
        UInt16(kVK_Function)
    ]

    static func isModifierKeyCode(_ keyCode: UInt16) -> Bool {
        modifierKeyCodes.contains(keyCode)
    }

    static func displayName(for keyCode: UInt16) -> String {
        if let mapped = table[Int(keyCode)] {
            return mapped
        }
        return "Key \(keyCode)"
    }

    private static let table: [Int: String] = [
        kVK_ANSI_A: "A",
        kVK_ANSI_B: "B",
        kVK_ANSI_C: "C",
        kVK_ANSI_D: "D",
        kVK_ANSI_E: "E",
        kVK_ANSI_F: "F",
        kVK_ANSI_G: "G",
        kVK_ANSI_H: "H",
        kVK_ANSI_I: "I",
        kVK_ANSI_J: "J",
        kVK_ANSI_K: "K",
        kVK_ANSI_L: "L",
        kVK_ANSI_M: "M",
        kVK_ANSI_N: "N",
        kVK_ANSI_O: "O",
        kVK_ANSI_P: "P",
        kVK_ANSI_Q: "Q",
        kVK_ANSI_R: "R",
        kVK_ANSI_S: "S",
        kVK_ANSI_T: "T",
        kVK_ANSI_U: "U",
        kVK_ANSI_V: "V",
        kVK_ANSI_W: "W",
        kVK_ANSI_X: "X",
        kVK_ANSI_Y: "Y",
        kVK_ANSI_Z: "Z",
        kVK_ANSI_0: "0",
        kVK_ANSI_1: "1",
        kVK_ANSI_2: "2",
        kVK_ANSI_3: "3",
        kVK_ANSI_4: "4",
        kVK_ANSI_5: "5",
        kVK_ANSI_6: "6",
        kVK_ANSI_7: "7",
        kVK_ANSI_8: "8",
        kVK_ANSI_9: "9",
        kVK_ANSI_Minus: "-",
        kVK_ANSI_Equal: "=",
        kVK_ANSI_LeftBracket: "[",
        kVK_ANSI_RightBracket: "]",
        kVK_ANSI_Backslash: "\\",
        kVK_ANSI_Semicolon: ";",
        kVK_ANSI_Quote: "'",
        kVK_ANSI_Comma: ",",
        kVK_ANSI_Period: ".",
        kVK_ANSI_Slash: "/",
        kVK_ANSI_Grave: "`",
        kVK_Space: "Space",
        kVK_Return: "Return ↩",
        kVK_Tab: "Tab ⇥",
        kVK_Delete: "Delete ⌫",
        kVK_ForwardDelete: "Fwd Del ⌦",
        kVK_Escape: "Esc",
        kVK_LeftArrow: "←",
        kVK_RightArrow: "→",
        kVK_UpArrow: "↑",
        kVK_DownArrow: "↓",
        kVK_Home: "Home",
        kVK_End: "End",
        kVK_PageUp: "PgUp",
        kVK_PageDown: "PgDn",
        kVK_F1: "F1",
        kVK_F2: "F2",
        kVK_F3: "F3",
        kVK_F4: "F4",
        kVK_F5: "F5",
        kVK_F6: "F6",
        kVK_F7: "F7",
        kVK_F8: "F8",
        kVK_F9: "F9",
        kVK_F10: "F10",
        kVK_F11: "F11",
        kVK_F12: "F12"
    ]
}
