import ControllerKit
import Foundation

extension GBButton: Codable, CodingKeyRepresentable {}

extension GBPadButton {
    private static let sources: [GBPadButton: String] = [
        .a: "a", .b: "b", .x: "x", .y: "y", .back: "back", .guide: "guide", .start: "start", .leftStick: "leftstick",
        .rightStick: "rightstick", .leftShoulder: "leftshoulder", .rightShoulder: "rightshoulder",
        .dpadUp: "dpup", .dpadDown: "dpdown", .dpadLeft: "dpleft", .dpadRight: "dpright",
    ]

    /// The button this is on a `family` controller; nil for none. The game is built with SDL2, which names face
    /// buttons by the letter printed on them.
    public func button(on family: ControllerFamily?) -> ControllerButton? {
        Self.sources[self].flatMap { ControllerButton(sdlSource: $0, on: family) }
    }

    /// Nil for a button bindings.cfg has no number for, such as the triggers.
    public init?(_ button: ControllerButton, on family: ControllerFamily?) {
        let source = button.sdlSource(on: family)
        guard let known = Self.sources.first(where: { $0.value == source })?.key else { return nil }
        self = known
    }
}

extension GBBindings {
    /// A controller's buttons.
    public typealias Pads = [GBButton: GBPadBind]

    /// The launcher's own: each controller model's buttons. The game reads only bindings.cfg.
    public static func controllersFile(game: URL) -> URL { game.appending(path: "controllers.json") }

    /// A profile without the file starts from its bindings.cfg, so nobody's buttons change.
    public static func controllerPads(game: URL) -> PerController<Pads> {
        .load(from: controllersFile(game: game)) ?? PerController(shared: read(game: game).pads)
    }

    /// Saves every controller's buttons, and gives the game those of `controller`, or of the last one used without one.
    public static func write(controllerPads: PerController<Pads>, game: URL, controller: ConnectedController?) throws {
        var pads = controllerPads
        pads.use(controller)
        try pads.save(to: controllersFile(game: game))
        var bindings = read(game: game)
        bindings.pads = pads.lastUsedValue
        try bindings.write(game: game)
    }

    /// Before the game starts: bindings.cfg gets the buttons of the controller in use. A profile whose buttons were
    /// never changed has no file, and is left as it is.
    public static func prepareLaunch(game: URL, controller: ConnectedController?) throws {
        guard let pads = PerController<Pads>.load(from: controllersFile(game: game)) else { return }
        try write(controllerPads: pads, game: game, controller: controller)
    }
}

extension GBBindings.Pads {
    /// Assigns a controller button. The one that had it gets the old one, and a second button (Select's and Start's)
    /// that is the same is cleared, so one press never does two things.
    public mutating func assign(_ new: GBPadButton, to button: GBButton) {
        var primary = mapValues(\.button)
        primary.trade(new.rawValue, to: button, unassigned: GBPadButton.unset.rawValue)
        for key in GBButton.allCases {
            var bind = self[key] ?? GBBindings.defaultPads[key]!
            bind.button = primary[key] ?? bind.button
            if new != .unset, bind.button1 == new.rawValue { bind.button1 = GBPadButton.unset.rawValue }
            self[key] = bind
        }
    }
}
