import Foundation

/// Maps between macOS virtual key codes (`NSEvent.keyCode`), SDL2 `SDL_Scancode` integers
/// (written to `gb-recompiled`'s `bindings.cfg`), and display names.
public enum SDLScancode {
    public static let unset = -1

    // Common SDL2 scancode constants (USB HID Usage Page 0x07).
    public static let a = 4, b = 5, c = 6, d = 7, e = 8, f = 9, g = 10, h = 11, i = 12
    public static let j = 13, k = 14, l = 15, m = 16, n = 17, o = 18, p = 19, q = 20, r = 21
    public static let s = 22, t = 23, u = 24, v = 25, w = 26, x = 27, y = 28, z = 29
    public static let returnKey = 40, escape = 41, backspace = 42, tab = 43, space = 44
    public static let right = 79, left = 80, down = 81, up = 82
    public static let leftCtrl = 224, leftShift = 225, leftAlt = 226, leftGUI = 227
    public static let rightCtrl = 228, rightShift = 229, rightAlt = 230, rightGUI = 231

    /// Converts a macOS virtual key code to an `SDL_Scancode` integer.
    public static func scancode(macKeyCode code: UInt16) -> Int? { macToSDL[code] }

    /// Human-readable SDL key name for a scancode integer, or "None" when unset.
    public static func name(for scancode: Int) -> String {
        guard scancode >= 0 else { return "None" }
        return sdlNames[scancode] ?? "Key \(scancode)"
    }

    public static let modifierKeyCodes: Set<UInt16> = [54, 55, 56, 57, 58, 59, 60, 61, 62]

    private static let macToSDL: [UInt16: Int] = [
        0: 4, 11: 5, 8: 6, 2: 7, 14: 8, 3: 9, 5: 10, 4: 11, 34: 12,
        38: 13, 40: 14, 37: 15, 46: 16, 45: 17, 31: 18, 35: 19, 12: 20, 15: 21,
        1: 22, 17: 23, 32: 24, 9: 25, 13: 26, 7: 27, 16: 28, 6: 29,
        18: 30, 19: 31, 20: 32, 21: 33, 23: 34, 22: 35, 26: 36, 28: 37, 25: 38, 29: 39,
        36: 40, 53: 41, 51: 42, 48: 43, 49: 44,
        27: 45, 24: 46, 33: 47, 30: 48, 42: 49, 41: 51, 39: 52, 50: 53, 43: 54, 47: 55, 44: 56,
        57: 57,
        122: 58, 120: 59, 99: 60, 118: 61, 96: 62, 97: 63, 98: 64, 100: 65, 101: 66, 109: 67, 103: 68, 111: 69,
        114: 73, 115: 74, 116: 75, 117: 76, 119: 77, 121: 78,
        124: 79, 123: 80, 125: 81, 126: 82,
        71: 83, 75: 84, 67: 85, 78: 86, 69: 87, 76: 88,
        83: 89, 84: 90, 85: 91, 86: 92, 87: 93, 88: 94, 89: 95, 91: 96, 92: 97, 82: 98, 65: 99,
        59: 224, 56: 225, 58: 226, 55: 227, 62: 228, 60: 229, 61: 230, 54: 231,
    ]

    private static let sdlNames: [Int: String] = [
        4: "A", 5: "B", 6: "C", 7: "D", 8: "E", 9: "F", 10: "G", 11: "H", 12: "I",
        13: "J", 14: "K", 15: "L", 16: "M", 17: "N", 18: "O", 19: "P", 20: "Q", 21: "R",
        22: "S", 23: "T", 24: "U", 25: "V", 26: "W", 27: "X", 28: "Y", 29: "Z",
        30: "1", 31: "2", 32: "3", 33: "4", 34: "5", 35: "6", 36: "7", 37: "8", 38: "9", 39: "0",
        40: "Return", 41: "Escape", 42: "Backspace", 43: "Tab", 44: "Space",
        45: "-", 46: "=", 47: "[", 48: "]", 49: "\\", 51: ";", 52: "'", 53: "`", 54: ",", 55: ".", 56: "/",
        57: "CapsLock",
        58: "F1", 59: "F2", 60: "F3", 61: "F4", 62: "F5", 63: "F6", 64: "F7", 65: "F8", 66: "F9", 67: "F10", 68: "F11", 69: "F12",
        73: "Insert", 74: "Home", 75: "PageUp", 76: "Delete", 77: "End", 78: "PageDown",
        79: "Right", 80: "Left", 81: "Down", 82: "Up",
        83: "Numlock", 84: "Keypad /", 85: "Keypad *", 86: "Keypad -", 87: "Keypad +", 88: "Keypad Enter",
        89: "Keypad 1", 90: "Keypad 2", 91: "Keypad 3", 92: "Keypad 4", 93: "Keypad 5",
        94: "Keypad 6", 95: "Keypad 7", 96: "Keypad 8", 97: "Keypad 9", 98: "Keypad 0", 99: "Keypad .",
        224: "Left Ctrl", 225: "Left Shift", 226: "Left Alt", 227: "Left GUI",
        228: "Right Ctrl", 229: "Right Shift", 230: "Right Alt", 231: "Right GUI",
    ]
}
