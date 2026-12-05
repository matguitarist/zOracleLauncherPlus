import Foundation

/// A Game Boy Color Zelda Oracle game built and launched by Oracle Launcher Plus.
public struct Game: Hashable, Identifiable, Sendable {
    public var rawValue: String
    /// Display name: "Oracle of Ages" / "Oracle of Seasons".
    public var name: String
    /// Full window title for the native port.
    public var windowTitle: String
    /// Supported No-Intro ROM name.
    public var romName: String
    /// CGB header title bytes (`0x134..0x13E`) for header validation.
    public var headerTitle: String
    /// Expected ROM size in bytes (1 MiB for both Oracles).
    public var size: Int
    /// Expected SHA-1 of the unmodified USA `.gbc` ROM.
    public var sha1: String
    /// Expected MD5 of the unmodified USA `.gbc` ROM (also the RetroAchievements hash).
    public var retroAchievementsHash: String
    /// Default `.gbc` filename.
    public var fileName: String
    /// Battery SRAM filename written by `gb-recompiled` (`gbrt_rom_title` + `.sav`).
    public var saveFileName: String
    /// Battery SRAM size in bytes (32 KiB for both Oracles, header byte `0x149 == 0x03`).
    public var saveSize: Int
    /// Native binary name built by CMake (`oracle_of_ages` / `oracle_of_seasons`).
    public var executableName: String
    /// Port label shown in UI and reports.
    public var port: String
    /// Subdirectory inside `oracle-recompiled` (`ages` / `seasons`).
    public var subdir: String
    /// Release names for media folder and emulator save discovery.
    public var releaseNames: [String]

    public var id: String { rawValue }

    public init(
        rawValue: String,
        name: String,
        windowTitle: String,
        romName: String,
        headerTitle: String,
        size: Int,
        sha1: String,
        retroAchievementsHash: String,
        fileName: String,
        saveFileName: String,
        saveSize: Int = 32_768,
        executableName: String,
        port: String,
        subdir: String,
        releaseNames: [String]
    ) {
        self.rawValue = rawValue
        self.name = name
        self.windowTitle = windowTitle
        self.romName = romName
        self.headerTitle = headerTitle
        self.size = size
        self.sha1 = sha1
        self.retroAchievementsHash = retroAchievementsHash
        self.fileName = fileName
        self.saveFileName = saveFileName
        self.saveSize = saveSize
        self.executableName = executableName
        self.port = port
        self.subdir = subdir
        self.releaseNames = releaseNames
    }

    public static let ages = Game(
        rawValue: "ages",
        name: "Oracle of Ages",
        windowTitle: "The Legend of Zelda: Oracle of Ages",
        romName: "Legend of Zelda, The - Oracle of Ages (USA)",
        headerTitle: "ZELDA NAYRU",
        size: 1_048_576,
        sha1: "880374fb978b18af4aa529e2e32f7ffb4d7dd2f4",
        retroAchievementsHash: "c4639cc61c049e5a085526bb6cac03bb",
        fileName: "oracle-of-ages.gbc",
        saveFileName: "ZELDA NAYRUAZ8E.sav",
        saveSize: 32_768,
        executableName: "oracle_of_ages",
        port: "oracle-recompiled",
        subdir: "ages",
        releaseNames: [
            "Legend of Zelda, The - Oracle of Ages (USA)",
            "Legend of Zelda, The - Oracle of Ages (USA, Australia)",
            "The Legend of Zelda - Oracle of Ages (USA)",
            "The Legend of Zelda: Oracle of Ages",
        ]
    )

    public static let seasons = Game(
        rawValue: "seasons",
        name: "Oracle of Seasons",
        windowTitle: "The Legend of Zelda: Oracle of Seasons",
        romName: "Legend of Zelda, The - Oracle of Seasons (USA)",
        headerTitle: "ZELDA DIN",
        size: 1_048_576,
        sha1: "ba1268290fb2b1b70505d2d7b5825fc8a4816a4b",
        retroAchievementsHash: "f2dc6c4e093e4f8c6cbea80e8dbd62cb",
        fileName: "oracle-of-seasons.gbc",
        saveFileName: "ZELDA DIN.sav",
        saveSize: 32_768,
        executableName: "oracle_of_seasons",
        port: "oracle-recompiled",
        subdir: "seasons",
        releaseNames: [
            "Legend of Zelda, The - Oracle of Seasons (USA)",
            "Legend of Zelda, The - Oracle of Seasons (USA, Australia)",
            "The Legend of Zelda - Oracle of Seasons (USA)",
            "The Legend of Zelda: Oracle of Seasons",
        ]
    )

    /// Both Oracle games in sidebar order.
    public static let allCases: [Game] = [.ages, .seasons]

    public init?(rawValue: String) {
        guard let game = Self.allCases.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = game
    }

    public var recipe: BuildRecipe { self == .seasons ? .seasons : .ages }
}
