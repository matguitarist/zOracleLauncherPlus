import Foundation
import Testing
@testable import zOracleLauncherPlusKit

@Suite("zOracleLauncherPlusKit")
struct KitTests {
    @Test("Game metadata matches oracle-recompiled expectations")
    func gameMetadata() {
        #expect(Game.allCases == [.ages, .seasons])
        #expect(Game.ages.size == 1_048_576)
        #expect(Game.seasons.size == 1_048_576)
        #expect(Game.ages.saveSize == 32_768)
        #expect(Game.seasons.saveSize == 32_768)
        #expect(Game.ages.saveFileName == "ZELDA NAYRUAZ8E.sav")
        #expect(Game.seasons.saveFileName == "ZELDA DIN.sav")
        #expect(Game.ages.retroAchievementsHash == "c4639cc61c049e5a085526bb6cac03bb")
        #expect(Game.seasons.retroAchievementsHash == "f2dc6c4e093e4f8c6cbea80e8dbd62cb")
    }

    @Test("ROMCheck rejects wrong size, other games, wrong versions, and patched ROMs")
    func romCheckDiagnostics() {
        #expect(throws: ROMCheck.Problem.wrongSize) {
            try ROMCheck.verify(data: Data(repeating: 0, count: 512))
        }

        // Build a synthetic 1 MiB GBC image with an unrelated title.
        var other = Data(repeating: 0, count: 1_048_576)
        other.replaceSubrange(0x0134..<0x013E, with: Array("POKEMON GS".utf8))
        #expect(throws: ROMCheck.Problem.otherGame("POKEMON GS")) {
            try ROMCheck.verify(data: other)
        }

        // Oracle of Ages title with valid header checksum -> otherVersion(.ages).
        var agesOther = Data(repeating: 0, count: 1_048_576)
        agesOther.replaceSubrange(0x0134..<0x013F, with: Array("ZELDA NAYRU".utf8))
        var sum: UInt8 = 0
        for i in 0x0134...0x014C { sum = sum &- agesOther[i] &- 1 }
        agesOther[0x014D] = sum
        #expect(ROMCheck.headerChecksumValid(agesOther))
        #expect(throws: ROMCheck.Problem.otherVersion(.ages)) {
            try ROMCheck.verify(data: agesOther)
        }

        // Corrupt header checksum -> patched(.ages).
        agesOther[0x014D] = sum ^ 0xFF
        #expect(throws: ROMCheck.Problem.patched(.ages)) {
            try ROMCheck.verify(data: agesOther)
        }
    }

    @Test("BuildRecipe generates macOS-ready CMakeLists and stable library key")
    func recipeAndCMake() {
        let cmake = BuildRecipe.ages.generatedCMakeLists()
        #expect(cmake.contains("project(oracle_of_ages C CXX)"))
        #expect(cmake.contains("../gbrecomp/runtime"))
        #expect(cmake.contains("hwtrace.c"))
        #expect(cmake.contains("menu_gui.cpp"))
        #expect(cmake.contains("asset_viewer.cpp"))
        #expect(cmake.contains("BUILD_RPATH \"@executable_path\""))
        #expect(BuildRecipe.ages.librariesKey == BuildRecipe.seasons.librariesKey)
        #expect(BuildRecipe.ages.librariesKey.count == 12)
        #expect(BuildRecipe.sharedSources.contains { $0.path == "gbrecomp/runtime/third_party/imgui" && $0.commit.count == 40 })
    }

    @Test("GameBuilder checks dynamic links and parses Ninja progress")
    func builderHelpers() {
        let otool = """
        oracle_of_ages:
        \t@rpath/libSDL2-2.0.0.dylib (compatibility version 3201.0.0)
        \t/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation
        \t/usr/lib/libSystem.B.dylib
        \t/opt/homebrew/opt/sdl2/lib/libSDL2-2.0.0.dylib
        """
        #expect(GameBuilder.disallowedLinks(in: otool) == ["/opt/homebrew/opt/sdl2/lib/libSDL2-2.0.0.dylib"])
        #expect(GameBuilder.parseNinjaProgress("[12/34] Building C object foo.c.o") ?? (0, 0) == (12, 34))
        #expect(GameBuilder.parseNinjaProgress("Linking C executable oracle_of_ages") == nil)
        let args = GameBuilder.gbrecompArguments(romLink: URL(fileURLWithPath: "/tmp/oracle_of_ages.gbc"),
                                                 outputDir: URL(fileURLWithPath: "/tmp/ages"))
        #expect(args == ["/tmp/oracle_of_ages.gbc", "-o", "/tmp/ages"])
        #expect(!args.contains("--prefix"))
    }

    @Test("GBBindings round-trips bindings.cfg and detects key conflicts")
    func bindingsRoundTrip() throws {
        var b = GBBindings()
        b.scale = 6
        b.vsync = false
        b.filter = .scale2x
        b.volume = 75
        b.speedPercent = 150
        b.showFPS = true
        b.scanlines = true
        b.autoSave = false
        b.keys[.a] = GBKeyBind(key0: SDLScancode.space, key1: SDLScancode.j)
        b.keys[.b] = GBKeyBind(key0: SDLScancode.space, key1: SDLScancode.k)

        let text = b.serialize()
        let parsed = GBBindings.parse(text)
        #expect(parsed == b)
        #expect(parsed.buttonsSharingKey(of: .a) == [.b])
        #expect(SDLScancode.scancode(macKeyCode: 49) == SDLScancode.space)
        #expect(SDLScancode.name(for: SDLScancode.space) == "Space")
    }

    @Test("ProfileBuilder install and update preserve saves and bindings.cfg")
    func profileInstallAndUpdate() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "zOracleTest-\(UUID())", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let build = root.appending(path: "build", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: build, withIntermediateDirectories: true)
        let bin = build.appending(path: "oracle_of_ages")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: bin)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bin.path)
        try Data("sdl".utf8).write(to: build.appending(path: "libSDL2-2.0.0.dylib"))

        let profile = root.appending(path: "profile", directoryHint: .isDirectory)
        let gameDir = try ProfileBuilder.install(build: build, executable: "oracle_of_ages", profile: profile,
                                                 info: ProfileBuilder.Info(game: .ages, version: "1", romSHA1: Game.ages.sha1))
        let save = gameDir.appending(path: "saves/\(Game.ages.saveFileName)")
        try Data(repeating: 0x42, count: SaveImport.size).write(to: save)
        var settings = GBBindings()
        settings.volume = 60
        try settings.write(game: gameDir)

        _ = try ProfileBuilder.update(build: build, executable: "oracle_of_ages", profile: profile,
                                      info: ProfileBuilder.Info(game: .ages, version: "2", romSHA1: Game.ages.sha1))
        #expect(ProfileBuilder.Info.read(from: profile)?.version == "2")
        #expect((try? Data(contentsOf: save))?.count == SaveImport.size)
        #expect(GBBindings.read(game: gameDir).volume == 60)
    }

    /// Reinstalling over a profile must never leave it half-deleted: either the new game is in place, or the
    /// old profile is whole. A folder that can't be deleted made removeItem stop halfway, after the saves had gone.
    @Test("A reinstall that fails keeps the old profile and its saves")
    func aReplaceThatFailsKeepsTheOldProfile() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appending(path: "zOracleReplace-\(UUID())", directoryHint: .isDirectory)
        let profile = root.appending(path: "Profiles/ABC", directoryHint: .isDirectory)
        let locked = profile.appending(path: "zz-locked", directoryHint: .isDirectory)
        defer {
            for path in [locked.path, root.appending(path: "Profiles/ABC.old/zz-locked").path] {
                try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
            }
            try? fm.removeItem(at: root)
        }
        let build = root.appending(path: "build", directoryHint: .isDirectory)
        try fm.createDirectory(at: build, withIntermediateDirectories: true)
        let bin = build.appending(path: "oracle_of_ages")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: bin)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bin.path)

        let save = profile.appending(path: "game/saves/\(Game.ages.saveFileName)")
        try fm.createDirectory(at: save.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x42, count: SaveImport.size).write(to: save)
        try fm.createDirectory(at: locked, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: locked.appending(path: "file"))
        for n in 0..<40 { try Data("\(n)".utf8).write(to: profile.appending(path: "log-\(n).txt")) }
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)

        let installed = try? ProfileBuilder.install(build: build, executable: "oracle_of_ages", profile: profile,
                                                    info: ProfileBuilder.Info(game: .ages, version: "2", romSHA1: Game.ages.sha1))
        let isNew = ProfileBuilder.Info.read(from: profile)?.version == "2"
            && fm.isExecutableFile(atPath: profile.appending(path: "game/oracle_of_ages").path)
        let isOld = fm.fileExists(atPath: save.path) && ProfileBuilder.Info.read(from: profile) == nil
            && (0..<40).allSatisfy { fm.fileExists(atPath: profile.appending(path: "log-\($0).txt").path) }
        #expect(installed == nil ? isOld : isNew, "half a profile: new \(isNew), old \(isOld)")
        #expect(!fm.fileExists(atPath: root.appending(path: "Profiles/ABC.partial").path))
    }

    @Test("SaveImport validates 32 KiB saves and SaveBackup round-trips zips")
    func savesAndBackups() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "zOracleSaves-\(UUID())", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let savesDir = root.appending(path: "saves", directoryHint: .isDirectory)
        let backupsDir = root.appending(path: "backups", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: savesDir, withIntermediateDirectories: true)

        let badSave = root.appending(path: "bad.sav")
        try Data(repeating: 1, count: 100).write(to: badSave)
        #expect(throws: SaveImport.Problem.wrongSize(100)) {
            try SaveImport.read(badSave)
        }

        let goodSave = root.appending(path: "good.sav")
        try Data(repeating: 0xAB, count: SaveImport.size).write(to: goodSave)
        let bytes = try SaveImport.read(goodSave)
        let target = savesDir.appending(path: Game.seasons.saveFileName)
        try SaveImport.install(bytes, as: target)

        let zip = try await SaveBackup(.oracle).backup(saves: savesDir, into: backupsDir, profileName: "Oracle of Seasons")
        #expect(SaveBackup(.oracle).list(in: backupsDir).count == 1)

        try Data(repeating: 0x00, count: SaveImport.size).write(to: target)
        try await SaveBackup(.oracle).restore(zip, into: savesDir)
        #expect((try? Data(contentsOf: target))?.first == 0xAB)
    }

    @Test("GameReport parses gb-recompiled log lines and excludes ROMs")
    func reportAndLogParsing() throws {
        let entries = GameReport.parser.parse("""
        [GBRT] Saved battery RAM for 'ZELDA DIN'
        [SRAM] BLOCKED write to 0xA000
        [host +infs] still read
        """).entries
        #expect(entries.count == 3)
        #expect(entries.first?.source == "GBRT")
        #expect(entries.first?.level == .info)
        #expect(entries.dropFirst().first?.level == .error)
        #expect(ProblemReport.isFailure(status: 0, stoppedByUser: false, crashFilesBefore: [], after: []) == false)
        #expect(ProblemReport.isFailure(status: 134, stoppedByUser: false, crashFilesBefore: [], after: []) == true)
        #expect(ProblemReport.isFailure(status: 15, stoppedByUser: true, crashFilesBefore: [], after: []) == false)

        let game = FileManager.default.temporaryDirectory.appending(path: "oracle-report-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: game) }
        for name in ["bindings.cfg", "crash_report_1.json", "oracle_of_ages.gbc", "oracle_of_ages_rom.c", "notes.txt"] {
            try Data("x".utf8).write(to: game.appending(path: name))
        }
        #expect(GameReport.files(game: game, sessionLog: nil).map(\.lastPathComponent) == ["bindings.cfg", "crash_report_1.json"])
        #expect(!GameReport.report.mayInclude(game.appending(path: "oracle_of_ages_rom.c")))
    }
}
