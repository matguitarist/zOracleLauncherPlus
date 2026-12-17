import Foundation

/// The 8 Game Boy buttons in `gb-recompiled`'s `menu_gui.h` index order (`GB_BTN_*`).
public enum GBButton: Int, CaseIterable, Identifiable, Sendable {
    case up = 0
    case down = 1
    case left = 2
    case right = 3
    case a = 4
    case b = 5
    case select = 6
    case start = 7

    public var id: Int { rawValue }

    public var name: String {
        switch self {
        case .up: "Up"
        case .down: "Down"
        case .left: "Left"
        case .right: "Right"
        case .a: "A"
        case .b: "B"
        case .select: "Select"
        case .start: "Start"
        }
    }
}

/// Scaling filter modes supported by `gb-recompiled` (`menu_gui.cpp` `filter <0|1|2>`).
public enum GBScaleFilter: Int, CaseIterable, Identifiable, Sendable {
    case nearest = 0
    case linear = 1
    case scale2x = 2

    public var id: Int { rawValue }
}

/// SDL_GameControllerButton integer values used in `bindings.cfg` `pad` lines.
public enum GBPadButton: Int, CaseIterable, Identifiable, Sendable {
    case unset = -1
    case a = 0
    case b = 1
    case x = 2
    case y = 3
    case back = 4
    case guide = 5
    case start = 6
    case leftStick = 7
    case rightStick = 8
    case leftShoulder = 9
    case rightShoulder = 10
    case dpadUp = 11
    case dpadDown = 12
    case dpadLeft = 13
    case dpadRight = 14

    public var id: Int { rawValue }
}

/// A button's keyboard binding (two SDL2 scancodes, `-1` = unset).
public struct GBKeyBind: Equatable, Sendable {
    public var key0: Int
    public var key1: Int

    public init(key0: Int, key1: Int = SDLScancode.unset) {
        self.key0 = key0
        self.key1 = key1
    }
}

/// A button's gamepad binding matching `gb-recompiled`'s `PadBind` struct.
public struct GBPadBind: Codable, Equatable, Sendable {
    public var button: Int
    public var button1: Int
    public var axis: Int
    public var axisDir: Int

    public init(button: Int, button1: Int = -1, axis: Int = -1, axisDir: Int = 0) {
        self.button = button
        self.button1 = button1
        self.axis = axis
        self.axisDir = axisDir
    }
}

/// Reads and writes `gb-recompiled`'s `bindings.cfg` inside a profile's `game/` folder.
public struct GBBindings: Equatable, Sendable {
    public static let fileName = "bindings.cfg"
    public static let scaleRange = 1...8

    public var keys: [GBButton: GBKeyBind] = Self.defaultKeys
    public var pads: [GBButton: GBPadBind] = Self.defaultPads
    public var deadzone: Float = 0.2
    public var scale: Int = 4
    public var vsync: Bool = true
    public var filter: GBScaleFilter = .nearest
    public var palette: Int = 0
    public var volume: Int = 100
    public var speedPercent: Int = 100
    public var showFPS: Bool = false
    public var scanlines: Bool = false
    public var autoSave: Bool = true

    public init() {}

    public static let defaultKeys: [GBButton: GBKeyBind] = [
        .up: GBKeyBind(key0: SDLScancode.up, key1: SDLScancode.w),
        .down: GBKeyBind(key0: SDLScancode.down, key1: SDLScancode.s),
        .left: GBKeyBind(key0: SDLScancode.left, key1: SDLScancode.a),
        .right: GBKeyBind(key0: SDLScancode.right, key1: SDLScancode.d),
        .a: GBKeyBind(key0: SDLScancode.z, key1: SDLScancode.j),
        .b: GBKeyBind(key0: SDLScancode.x, key1: SDLScancode.k),
        .select: GBKeyBind(key0: SDLScancode.rightShift, key1: SDLScancode.backspace),
        .start: GBKeyBind(key0: SDLScancode.returnKey, key1: SDLScancode.unset),
    ]

    public static let defaultPads: [GBButton: GBPadBind] = [
        .up: GBPadBind(button: GBPadButton.dpadUp.rawValue, button1: -1, axis: 1, axisDir: -1),
        .down: GBPadBind(button: GBPadButton.dpadDown.rawValue, button1: -1, axis: 1, axisDir: 1),
        .left: GBPadBind(button: GBPadButton.dpadLeft.rawValue, button1: -1, axis: 0, axisDir: -1),
        .right: GBPadBind(button: GBPadButton.dpadRight.rawValue, button1: -1, axis: 0, axisDir: 1),
        .a: GBPadBind(button: GBPadButton.a.rawValue),
        .b: GBPadBind(button: GBPadButton.b.rawValue),
        .select: GBPadBind(button: GBPadButton.back.rawValue, button1: GBPadButton.x.rawValue),
        .start: GBPadBind(button: GBPadButton.start.rawValue, button1: GBPadButton.y.rawValue),
    ]

    public static func clampVolume(_ value: Int) -> Int { min(100, max(0, value)) }
    public static func clampScale(_ value: Int) -> Int { min(8, max(1, value)) }
    public static func clampSpeed(_ value: Int) -> Int { min(500, max(10, value)) }

    /// Other buttons sharing the primary key (`key0`) of `button`.
    public func buttonsSharingKey(of button: GBButton) -> [GBButton] {
        guard let sc = keys[button]?.key0, sc >= 0 else { return [] }
        return GBButton.allCases.filter { $0 != button && keys[$0]?.key0 == sc }
    }

    public static func read(game: URL) -> GBBindings {
        let file = game.appending(path: fileName)
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return GBBindings() }
        return parse(text)
    }

    public static func parse(_ text: String) -> GBBindings {
        var result = GBBindings()
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let parts = rawLine.split(whereSeparator: \.isWhitespace)
            guard let head = parts.first else { continue }
            switch head {
            case "key" where parts.count >= 4:
                if let idx = Int(parts[1]), let btn = GBButton(rawValue: idx),
                   let k0 = Int(parts[2]), let k1 = Int(parts[3]) {
                    result.keys[btn] = GBKeyBind(key0: k0, key1: k1)
                }
            case "pad" where parts.count >= 6:
                if let idx = Int(parts[1]), let btn = GBButton(rawValue: idx),
                   let b0 = Int(parts[2]), let b1 = Int(parts[3]),
                   let axis = Int(parts[4]), let dir = Int(parts[5]) {
                    result.pads[btn] = GBPadBind(button: b0, button1: b1, axis: axis, axisDir: dir)
                }
            case "deadzone" where parts.count >= 2:
                if let dz = Float(parts[1]) { result.deadzone = min(0.9, max(0.05, dz)) }
            case "scale" where parts.count >= 2:
                if let v = Int(parts[1]) { result.scale = clampScale(v) }
            case "vsync" where parts.count >= 2:
                if let v = Int(parts[1]) { result.vsync = v != 0 }
            case "filter" where parts.count >= 2:
                if let v = Int(parts[1]), let f = GBScaleFilter(rawValue: v) { result.filter = f }
            case "palette" where parts.count >= 2:
                if let v = Int(parts[1]), (0..<4).contains(v) { result.palette = v }
            case "volume" where parts.count >= 2:
                if let v = Int(parts[1]) { result.volume = clampVolume(v) }
            case "speed" where parts.count >= 2:
                if let v = Int(parts[1]) { result.speedPercent = clampSpeed(v) }
            case "show_fps" where parts.count >= 2:
                if let v = Int(parts[1]) { result.showFPS = v != 0 }
            case "scanlines" where parts.count >= 2:
                if let v = Int(parts[1]) { result.scanlines = v != 0 }
            case "auto_save" where parts.count >= 2:
                if let v = Int(parts[1]) { result.autoSave = v != 0 }
            default:
                break
            }
        }
        return result
    }

    public func serialize() -> String {
        var lines: [String] = []
        for btn in GBButton.allCases {
            let k = keys[btn] ?? Self.defaultKeys[btn]!
            let p = pads[btn] ?? Self.defaultPads[btn]!
            lines.append("key \(btn.rawValue) \(k.key0) \(k.key1)")
            lines.append("pad \(btn.rawValue) \(p.button) \(p.button1) \(p.axis) \(p.axisDir)")
        }
        lines.append(String(format: "deadzone %.6f", deadzone))
        lines.append("scale \(Self.clampScale(scale))")
        lines.append("vsync \(vsync ? 1 : 0)")
        lines.append("filter \(filter.rawValue)")
        lines.append("palette \(palette)")
        lines.append("volume \(Self.clampVolume(volume))")
        lines.append("speed \(Self.clampSpeed(speedPercent))")
        lines.append("show_fps \(showFPS ? 1 : 0)")
        lines.append("scanlines \(scanlines ? 1 : 0)")
        lines.append("auto_save \(autoSave ? 1 : 0)")
        return lines.joined(separator: "\n") + "\n"
    }

    public func write(game: URL) throws {
        try FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
        try serialize().write(to: game.appending(path: Self.fileName), atomically: true, encoding: .utf8)
    }
}
