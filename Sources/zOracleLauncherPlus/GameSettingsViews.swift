import AppKit
import GameController
import SwiftUI
import zOracleLauncherPlusKit

struct LoadKey: Equatable {
    var profile: UUID
    var playing: Bool
}

struct SettingsGamePicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section {
            Picker("Game", selection: $model.activeGame) {
                ForEach(Game.allCases) { game in
                    Text(verbatim: game.name).tag(game)
                }
            }
            if let profile = model.currentProfile {
                LabeledContent("Profile", value: profile.name)
            }
        } footer: {
            if model.isPlaying {
                Text("Quit the game to change these settings.")
            } else if let profile = model.currentProfile {
                Text("Changes apply the next time you play \(profile.name).")
            }
        }
    }
}

struct NotInstalledSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            Text("Build \(model.activeGame.name) first. Its settings appear here once it's installed.")
                .foregroundStyle(.secondary)
        }
    }
}

struct SaveErrorSection: View {
    let message: String?

    var body: some View {
        if let message {
            Section {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
        }
    }
}

// MARK: Display

struct DisplaySettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var bindings = GBBindings()
    @State private var loadedFor: UUID?
    @State private var saveError: String?

    var body: some View {
        SettingsGamePicker()
        if let profile = model.currentProfile {
            form
                .task(id: LoadKey(profile: profile.uuid, playing: model.isPlaying)) { load(profile) }
                .onChange(of: bindings) { old, new in
                    guard loadedFor == profile.uuid, old != new else { return }
                    save(profile)
                }
        } else {
            NotInstalledSection()
        }
    }

    @ViewBuilder private var form: some View {
        Section {
            Picker("Window size", selection: $bindings.scale) {
                ForEach(GBBindings.scaleRange, id: \.self) { scale in
                    Text(verbatim: "\(scale)× (\(160 * scale) × \(144 * scale))").tag(scale)
                }
            }
            Toggle("Vertical sync", isOn: $bindings.vsync)
            Toggle("Show frame rate", isOn: $bindings.showFPS)
        } header: {
            Text("Window")
        } footer: {
            Text("While you play, press Escape to open the in-game menu, F5 to quick-save, and F7 to quick-load.")
        }
        .disabled(model.isPlaying)

        Section {
            Picker("Scaling", selection: $bindings.filter) {
                Text("Pixel-perfect").tag(GBScaleFilter.nearest)
                Text("Smooth").tag(GBScaleFilter.linear)
                Text("Scale2x").tag(GBScaleFilter.scale2x)
            }
            .help("How the 160 × 144 Game Boy Color picture is enlarged")
            Toggle("Scanlines", isOn: $bindings.scanlines)
            Toggle(isOn: $bindings.autoSave) {
                Text("Auto-save SRAM")
                Text("Periodically saves battery RAM while you play.")
            }
        } header: {
            Text("Picture")
        }
        .disabled(model.isPlaying)

        SaveErrorSection(message: saveError)
    }

    private func load(_ profile: Profile) {
        loadedFor = nil
        bindings = GBBindings.read(game: profile.gameFolder)
        saveError = nil
        loadedFor = profile.uuid
    }

    private func save(_ profile: Profile) {
        guard !model.isPlaying else { return }
        do {
            try bindings.write(game: profile.gameFolder)
            saveError = nil
        } catch {
            saveError = String(localized: "Unable to save the display settings: \(error.localizedDescription)")
            model.log.post(.error, "Unable to save the display settings: \(error.localizedDescription)", source: "Settings")
        }
    }
}

// MARK: Sound

struct SoundSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var bindings = GBBindings()
    @State private var loadedFor: UUID?
    @State private var saveError: String?

    var body: some View {
        SettingsGamePicker()
        if let profile = model.currentProfile {
            form
                .task(id: LoadKey(profile: profile.uuid, playing: model.isPlaying)) { load(profile) }
                .onChange(of: bindings) { old, new in
                    guard loadedFor == profile.uuid, old != new else { return }
                    save(profile)
                }
        } else {
            NotInstalledSection()
        }
    }

    @ViewBuilder private var form: some View {
        Section {
            LabeledContent("Volume") {
                HStack(spacing: Space.sm) {
                    Slider(value: volume, in: 0...100) {
                        Text("Volume")
                    } minimumValueLabel: {
                        Image(systemName: "speaker.fill").foregroundStyle(.secondary).accessibilityHidden(true)
                    } maximumValueLabel: {
                        Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    .labelsHidden()
                    .accessibilityValue(Text(percent(bindings.volume)))
                    ZStack(alignment: .trailing) {
                        Text(percent(100)).hidden()
                        Text(percent(bindings.volume))
                    }
                    .monospacedDigit()
                    .accessibilityHidden(true)
                }
            }
            Picker("Game speed", selection: $bindings.speedPercent) {
                Text("50%").tag(50)
                Text("100%").tag(100)
                Text("150%").tag(150)
                Text("200%").tag(200)
                Text("300%").tag(300)
            }
        }
        .disabled(model.isPlaying)
        SaveErrorSection(message: saveError)
    }

    private var volume: Binding<Double> {
        Binding { Double(bindings.volume) } set: { bindings.volume = GBBindings.clampVolume(Int(($0 / 5).rounded()) * 5) }
    }

    private func percent(_ value: Int) -> String { (Double(value) / 100).formatted(.percent) }

    private func load(_ profile: Profile) {
        loadedFor = nil
        bindings = GBBindings.read(game: profile.gameFolder)
        saveError = nil
        loadedFor = profile.uuid
    }

    private func save(_ profile: Profile) {
        guard !model.isPlaying else { return }
        do {
            try bindings.write(game: profile.gameFolder)
            saveError = nil
        } catch {
            saveError = String(localized: "Unable to save the sound settings: \(error.localizedDescription)")
            model.log.post(.error, "Unable to save the sound settings: \(error.localizedDescription)", source: "Settings")
        }
    }
}

// MARK: Controls

struct ControlsSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var bindings = GBBindings()
    @State private var loadedFor: UUID?
    @State private var saveError: String?
    @State private var controllers = ControllerMonitor()
    @State private var listening: GBButton?
    @State private var monitor: Any?

    var body: some View {
        SettingsGamePicker()
        if let profile = model.currentProfile {
            form
                .task(id: LoadKey(profile: profile.uuid, playing: model.isPlaying)) { load(profile) }
                .onChange(of: bindings) { old, new in
                    guard loadedFor == profile.uuid, old != new else { return }
                    save(profile)
                }
                .onChange(of: listening) { _, target in target == nil ? stopListening() : startListening() }
                .onDisappear { listening = nil }
        } else {
            NotInstalledSection()
        }
    }

    @ViewBuilder private var form: some View {
        Section {
            Grid(alignment: .leading, horizontalSpacing: Space.lg, verticalSpacing: Space.xs) {
                GridRow(alignment: .firstTextBaseline) {
                    Text("Button")
                    Text("Keyboard")
                    VStack(alignment: .leading) {
                        Text("Controller")
                        Text(connected)
                            .font(.caption)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .help(connected)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                ForEach(GBButton.allCases) { button in
                    GridRow(alignment: .firstTextBaseline) {
                        HStack(spacing: Space.xs) {
                            Text(button.title)
                            if let action = button.action {
                                Text(action).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        keyCell(button)
                        padCell(button)
                    }
                }
            }
            .tint(.primary)
            HStack {
                Spacer()
                Button("Restore Defaults") {
                    bindings.keys = GBBindings.defaultKeys
                    bindings.pads = GBBindings.defaultPads
                    bindings.deadzone = 0.2
                }
                .disabled(bindings.keys == GBBindings.defaultKeys && bindings.pads == GBBindings.defaultPads)
            }
        } header: {
            Text("Player 1")
        } footer: {
            Text("Click a key, then press the new one. The keyboard and a controller work at the same time, and the left stick moves like the d-pad.")
        }
        .disabled(model.isPlaying)
        SaveErrorSection(message: saveError)
    }

    private var connected: String {
        controllers.names.isEmpty ? String(localized: "None connected") : controllers.names.formatted(.list(type: .and))
    }

    private func padCell(_ button: GBButton) -> some View {
        let selection = Binding<GBPadButton>(
            get: { GBPadButton(rawValue: bindings.pads[button]?.button ?? -1) ?? .unset },
            set: { newValue in
                var bind = bindings.pads[button] ?? GBBindings.defaultPads[button]!
                bind.button = newValue.rawValue
                bindings.pads[button] = bind
            }
        )
        return Picker(button.title, selection: selection) {
            ForEach(GBPadButton.allCases) { choice in
                Text(choice.title).tag(choice)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(Text("Controller button for \(button.title)"))
    }

    private func keyCell(_ button: GBButton) -> some View {
        let warning = conflict(button)
        let scancode = bindings.keys[button]?.key0 ?? SDLScancode.unset
        return HStack(spacing: Space.xs) {
            Button {
                listening = listening == button ? nil : button
            } label: {
                Text(listening == button ? String(localized: "Press a key…") : KeyTitle.title(SDLScancode.name(for: scancode)))
                    .foregroundStyle(listening == button ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(.primary))
                    .frame(minWidth: 112)
            }
            .buttonStyle(.bordered)
            .contextMenu {
                Button("Clear Key") {
                    var bind = bindings.keys[button] ?? GBBindings.defaultKeys[button]!
                    bind.key0 = SDLScancode.unset
                    bindings.keys[button] = bind
                }
                Button("Restore Default Key") {
                    bindings.keys[button] = GBBindings.defaultKeys[button]
                }
            }
            .accessibilityLabel(Text("Key for \(button.title)"))
            .accessibilityValue(Text(KeyTitle.title(SDLScancode.name(for: scancode))))
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .opacity(warning == nil ? 0 : 1)
                .help(warning ?? "")
                .accessibilityHidden(warning == nil)
                .accessibilityLabel(Text(warning ?? ""))
        }
    }

    private func conflict(_ button: GBButton) -> String? {
        let others = bindings.buttonsSharingKey(of: button)
        guard !others.isEmpty else { return nil }
        return String(localized: "Also used for \(others.map(\.title).formatted(.list(type: .and))).")
    }

    private func startListening() {
        stopListening()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            guard let target = listening else { return event }
            if event.type == .keyDown, event.keyCode == 53 {
                listening = nil
                return nil
            }
            if event.type == .flagsChanged {
                guard SDLScancode.modifierKeyCodes.contains(event.keyCode), Self.isDown(event) else { return nil }
            }
            if let sc = SDLScancode.scancode(macKeyCode: event.keyCode) {
                var bind = bindings.keys[target] ?? GBBindings.defaultKeys[target]!
                bind.key0 = sc
                bindings.keys[target] = bind
                listening = nil
            }
            return nil
        }
    }

    private func stopListening() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private static func isDown(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags
        switch event.keyCode {
        case 56, 60: return flags.contains(.shift)
        case 59, 62: return flags.contains(.control)
        case 58, 61: return flags.contains(.option)
        case 55, 54: return flags.contains(.command)
        case 57: return flags.contains(.capsLock)
        default: return false
        }
    }

    private func load(_ profile: Profile) {
        loadedFor = nil
        listening = nil
        bindings = GBBindings.read(game: profile.gameFolder)
        saveError = nil
        loadedFor = profile.uuid
    }

    private func save(_ profile: Profile) {
        guard !model.isPlaying else { return }
        do {
            try bindings.write(game: profile.gameFolder)
            saveError = nil
        } catch {
            saveError = String(localized: "Unable to save the controls: \(error.localizedDescription)")
            model.log.post(.error, "Unable to save the controls: \(error.localizedDescription)", source: "Settings")
        }
    }
}

extension GBButton {
    var title: String {
        switch self {
        case .up: String(localized: "Up")
        case .down: String(localized: "Down")
        case .left: String(localized: "Left")
        case .right: String(localized: "Right")
        case .start: String(localized: "Start")
        case .select: String(localized: "Select")
        case .a, .b: name
        }
    }

    var action: String? {
        switch self {
        case .a: String(localized: "Item A / Talk")
        case .b: String(localized: "Item B")
        case .select: String(localized: "Map")
        case .start: String(localized: "Inventory")
        default: nil
        }
    }
}

extension GBPadButton {
    var title: String {
        switch self {
        case .unset: String(localized: "Not set")
        case .a: String(localized: "Bottom Button")
        case .b: String(localized: "Right Button")
        case .x: String(localized: "Left Button")
        case .y: String(localized: "Top Button")
        case .back: String(localized: "Back (View)")
        case .guide: String(localized: "Home")
        case .start: String(localized: "Start (Menu)")
        case .leftStick: String(localized: "Left Stick Press")
        case .rightStick: String(localized: "Right Stick Press")
        case .leftShoulder: String(localized: "Left Shoulder")
        case .rightShoulder: String(localized: "Right Shoulder")
        case .dpadUp: String(localized: "D-pad Up")
        case .dpadDown: String(localized: "D-pad Down")
        case .dpadLeft: String(localized: "D-pad Left")
        case .dpadRight: String(localized: "D-pad Right")
        }
    }
}

enum KeyTitle {
    static func title(_ name: String) -> String {
        switch name.lowercased() {
        case "none", "": String(localized: "Not set")
        case "up": String(localized: "Up Arrow")
        case "down": String(localized: "Down Arrow")
        case "left": String(localized: "Left Arrow")
        case "right": String(localized: "Right Arrow")
        case "return", "enter": String(localized: "Return")
        case "space": String(localized: "Space")
        case "tab": String(localized: "Tab")
        case "escape": String(localized: "Escape")
        case "backspace": String(localized: "Delete")
        case "delete": String(localized: "Forward Delete")
        case "capslock": String(localized: "Caps Lock")
        case "left shift", "lshift": String(localized: "Left Shift")
        case "right shift", "rshift": String(localized: "Right Shift")
        case "left ctrl", "lctrl": String(localized: "Left Control")
        case "right ctrl", "rctrl": String(localized: "Right Control")
        case "left alt": String(localized: "Left Option")
        case "right alt": String(localized: "Right Option")
        case "left gui": String(localized: "Left Command")
        case "right gui": String(localized: "Right Command")
        default: name.hasPrefix("Keypad") ? name.replacingOccurrences(of: "Keypad", with: String(localized: "Keypad")) : name
        }
    }
}

@MainActor @Observable
final class ControllerMonitor {
    private(set) var names: [String] = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        refresh()
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
    }

    private func refresh() { names = Self.connected() }

    static func connected() -> [String] {
        GCController.controllers().map { $0.vendorName ?? String(localized: "Controller") }
    }
}
