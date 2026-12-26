import AchievementsKitUI
import AppKit
import AppTestKit
import ArchiveKit
import ControllerKit
import LogKit
import ProcessKit
import SwiftData
import zOracleLauncherPlusKit

extension SelfTest {
    static func runIfRequested(model: AppModel) {
        run {
            let before = (try? model.context.fetchCount(FetchDescriptor<Profile>())) ?? -1
            check("the database opens empty", before == 0, "\(before) profiles")
            model.context.insert(Profile(name: "Self-test", gameVersion: BuildRecipe.currentVersion, game: .ages))
            try? model.context.save()
            check("a profile is saved and read back",
                  (try? model.context.fetch(FetchDescriptor<Profile>()))?.map(\.name) == ["Self-test"])
            check("the database file is in the test folder",
                  FileManager.default.fileExists(atPath: Store.url.path) && Store.url.path.hasPrefix("/tmp/"))
            try? model.context.delete(model: Profile.self)
            try? model.context.save()

            // S-001: choosing a ROM
            let folder = URL(fileURLWithPath: "/tmp/zOracleLauncherPlus-self-roms", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let fake = folder.appending(path: "Oracle of Ages.gbc")
            try? Data(repeating: 0, count: Game.ages.size).write(to: fake)
            check("the welcome page starts empty", model.welcome == .empty, "\(model.welcome)")
            await model.choose(fake)
            check("a file that isn't a ROM is refused with its reason", model.welcome == .failed(.notROM, fake.lastPathComponent), "\(model.welcome)")
            check("a refused file isn't kept", model.rom == nil)
            try? await Task.sleep(for: .milliseconds(300))
            check("the refusal is in the log", model.log.entries.contains { $0.source == "ROM" && $0.level == .warning })
            try? FileManager.default.removeItem(at: folder)

            // S-002: build tools & recipes
            if GameBuilder.Toolchain.hasCommandLineTools() {
                check("the Command Line Tools are found", true)
            } else {
                skip("this Mac has no Command Line Tools")
            }
            for game in Game.allCases {
                check("\(game.name)'s recipe pins every source to a full commit",
                      game.recipe.sources.allSatisfy { $0.commit.count == 40 } && game.recipe.game == game)
            }

            // Optional real ROM checks (AGES_ROM_PATH / SEASONS_ROM_PATH)
            for game in Game.allCases {
                await checkGame(game, model: model)
            }
            model.sidebar = .ages

            // About credits
            let about = AboutCredits.make(versions: [.ages: BuildRecipe.currentVersion])
            var links = Set<URL>()
            about.enumerateAttribute(.link, in: NSRange(location: 0, length: about.length)) { value, _, _ in
                if let url = value as? URL { links.insert(url) }
            }
            check("About shows each game's recipe or that it isn't built",
                  about.string.contains(String(localized: "\(Game.ages.name) built from recipe \(BuildRecipe.currentVersion)"))
                  && about.string.contains(String(localized: "\(Game.seasons.name) not built yet")), about.string)
            check("About links to oracle-recompiled, gb-recompiled, the controller icons and their licenses",
                  links == Set([Credits.oracleRecompiled, Credits.oracleRecompiledLicense, Credits.gbRecompiled, Credits.gbRecompiledLicense, ControllerIcons.creditURL]), "\(links)")
            check("About lists every pinned source with its commit",
                  !BuildRecipe.allSources.isEmpty && BuildRecipe.allSources.allSatisfy { $0.commitURL.absoluteString.hasSuffix("/commit/" + $0.commit) && $0.commit.count == 40 },
                  "\(BuildRecipe.allSources.count) sources")

            await checkArtAndImport(model: model)
            await checkGameSettings(model: model)
            await checkManageProfiles(model: model)
            await checkSaveBackups(model: model)
            await checkProblemReport(model: model)
            await checkDataFolderMove(model: model)
            await checkSidebar(model: model)
        }
    }

    static func romVariable(_ game: Game) -> String {
        game == .seasons ? "SEASONS_ROM_PATH" : "AGES_ROM_PATH"
    }

    private static func checkGame(_ game: Game, model: AppModel) async {
        let variable = romVariable(game)
        guard let real = ProcessInfo.processInfo.environment[variable] else {
            skip("\(game.name)'s ROM: set \(variable) to check it")
            return
        }
        model.sidebar = SidebarItem(Game.allCases.first { $0 != game }!)
        await model.choose(URL(fileURLWithPath: real))
        check("\(game.name)'s ROM is accepted and opens its page", model.activeGame == game && model.welcome == .ready, "\(model.activeGame) \(model.welcome)")
        guard ProcessInfo.processInfo.environment["APP_SELFTEST_BUILD"] == "1" else {
            skip("building \(game.name): set \(variable) and APP_SELFTEST_BUILD=1")
            return
        }
        model.startInstall()
        for _ in 0..<12000 where model.installTask != nil {
            try? await Task.sleep(for: .milliseconds(100))
        }
        let profiles = ((try? model.context.fetch(FetchDescriptor<Profile>())) ?? []).filter { $0.game == game }
        check("the build adds one \(game.name) profile", profiles.count == 1 && profiles.first?.name == game.name, model.install?.failure ?? "")
        model.cancelInstall()
    }

    private static func checkGameSettings(model: AppModel) async {
        let profile = Profile(name: "Settings", gameVersion: BuildRecipe.currentVersion, game: .seasons)
        model.context.insert(profile)
        try? model.context.save()
        defer {
            try? FileManager.default.removeItem(at: profile.folder)
            model.context.delete(profile)
            try? model.context.save()
        }
        try? FileManager.default.createDirectory(at: profile.gameFolder, withIntermediateDirectories: true)
        var settings = GBBindings()
        settings.scale = 5
        settings.filter = .scale2x
        settings.volume = 65
        settings.keys[.a] = GBKeyBind(key0: SDLScancode.space, key1: SDLScancode.j)
        do {
            try settings.write(game: profile.gameFolder)
        } catch {
            check("bindings.cfg is saved in the profile", false, error.localizedDescription)
            return
        }
        check("bindings.cfg round-trips cleanly", GBBindings.read(game: profile.gameFolder) == settings)
        // Each controller keeps its own buttons, and the game gets those of the one in use.
        let stadia = ConnectedController(name: "Stadia Controller"), pro = ConnectedController(name: "Pro Controller")
        var pads = GBBindings.controllerPads(game: profile.gameFolder)
        pads[stadia].assign(.x, to: .a)
        do {
            try GBBindings.write(controllerPads: pads, game: profile.gameFolder, controller: stadia)
            let saved = GBBindings.read(game: profile.gameFolder).pads
            check("a button assigned on one controller reaches the game, and leaves Select", saved[.a]?.button == 2 && saved[.select]?.button1 == -1, "\(saved)")
            try GBBindings.prepareLaunch(game: profile.gameFolder, controller: pro)
            check("another controller starts with its own buttons", GBBindings.read(game: profile.gameFolder) == settings)
        } catch {
            check("each controller's buttons are saved", false, error.localizedDescription)
        }
    }

    private static func checkArtAndImport(model: AppModel) async {
        let fm = FileManager.default
        SeedData.addPlaceholderArt()
        model.gameArt = [:]
        model.refreshArt()
        for _ in 0..<50 where model.gameArt.count < Game.allCases.count { try? await Task.sleep(for: .milliseconds(100)) }
        check("each game's backdrop, logo and box art are found", Game.allCases.allSatisfy { game in
            let art = model.gameArt[game]
            return art?.backdrop != nil && art?.logo != nil && art?.box != nil
        }, "\(model.gameArt)")
        model.showsArt = false
        check("Show my game art off hides it", model.gameArt.isEmpty)
        model.showsArt = true

        let achievements = model.achievements
        check("RetroAchievements starts signed out", achievements.store.account == nil && achievements.progress.isEmpty)
        achievements.showSample(SeedAchievements.all)
        check("signed in, each game shows its achievements", achievements.store.username == "Player"
              && Game.allCases.allSatisfy { achievements.progress[$0]?.unlockedCount == 2 })
        achievements.reset()
        check("Sign Out forgets the account and achievements", achievements.store.account == nil && achievements.progress.isEmpty)

        let profile = Profile(name: "Imported", gameVersion: BuildRecipe.currentVersion, game: .seasons)
        model.context.insert(profile)
        try? model.context.save()
        try? fm.createDirectory(at: profile.saveFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(repeating: 9, count: SaveImport.size).write(to: profile.saveFile)
        let found = model.emulatorSaves(for: profile)
        check("Oracle of Seasons emulator save is offered by release name", !found.isEmpty, "\(found)")
        if let save = found.first {
            let ok = await model.importSave(profile, from: save)
            check("importing backs up the old save, then replaces it", ok
                  && (try? Data(contentsOf: profile.saveFile)) == Data(repeating: 3, count: SaveImport.size)
                  && SaveBackup(.oracle).list(in: DataFolder.backups(for: profile.uuid)).contains { $0.name.contains(String(localized: "before import")) },
                  model.backupError ?? "")
        }
        try? fm.removeItem(at: profile.folder)
        try? fm.removeItem(at: DataFolder.backups(for: profile.uuid))
        model.context.delete(profile)
        try? model.context.save()
        model.backupError = nil
        model.backupMessage = nil
    }

    private static func checkManageProfiles(model: AppModel) async {
        let fm = FileManager.default
        let original = Profile(name: "Managed", gameVersion: BuildRecipe.currentVersion, game: .ages)
        model.context.insert(original)
        try? model.context.save()
        for path in ["saves/\(Game.ages.saveFileName)", "bindings.cfg", Game.ages.executableName] {
            let file = original.gameFolder.appending(path: path)
            try? fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(path.utf8).write(to: file)
        }
        model.rename(original, to: "  My   Quest ")
        check("Rename cleans the name", original.name == "My Quest")
        let copy = await model.duplicate(original)
        check("Duplicate adds a copy and puts it on the Play page",
              copy?.name == "My Quest \(String(localized: "Copy"))" && model.currentProfile?.uuid == copy?.uuid, copy?.name ?? "none")
        if let copy {
            model.delete(copy, keepSaves: false)
            check("Delete without saves removes the copy", !fm.fileExists(atPath: copy.folder.path))
        }
        model.delete(original, keepSaves: true)
        var keptFolder: URL?
        if case .kept(_, let folder) = model.profileMessage { keptFolder = folder }
        check("Delete, Keep Saves moves saves and bindings.cfg to Kept Saves",
              keptFolder.map { fm.fileExists(atPath: $0.appending(path: "saves/\(Game.ages.saveFileName)").path) && fm.fileExists(atPath: $0.appending(path: "bindings.cfg").path) } == true)
        let again = Profile(name: "My Quest", gameVersion: BuildRecipe.currentVersion, game: .ages)
        model.context.insert(again)
        try? model.context.save()
        let againSave = again.gameFolder.appending(path: "saves/\(Game.ages.saveFileName)")
        try? fm.createDirectory(at: againSave.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("again".utf8).write(to: againSave)
        model.delete(again, keepSaves: true)
        var secondFolder: URL?
        if case .kept(_, let folder) = model.profileMessage { secondFolder = folder }
        check("Keep Saves again under the same name keeps the first saves too",
              secondFolder != nil && secondFolder != keptFolder
                  && keptFolder.map { fm.fileExists(atPath: $0.appending(path: "saves/\(Game.ages.saveFileName)").path) } == true,
              secondFolder?.lastPathComponent ?? "none")
        for folder in [keptFolder, secondFolder].compactMap(\.self) { try? fm.removeItem(at: folder) }
        model.profileMessage = nil
    }

    private static func checkSaveBackups(model: AppModel) async {
        let fm = FileManager.default
        let profile = Profile(name: "Backed", gameVersion: BuildRecipe.currentVersion, game: .ages)
        model.context.insert(profile)
        try? model.context.save()
        let saves = SaveLayout.oracle.saves(game: profile.gameFolder)
        try? fm.createDirectory(at: saves, withIntermediateDirectories: true)
        let backups = DataFolder.backups(for: profile.uuid)
        let none = await model.backUpSaves(profile)
        check("a profile with no saves says so", none == nil && model.backupError == SaveBackup.Failure.noSaves.message, model.backupError ?? "")
        try? Data("link".utf8).write(to: saves.appending(path: Game.ages.saveFileName))
        let zip = await model.backUpSaves(profile)
        check("Back Up Saves zips saves into Backups/<id>/", zip.map { fm.fileExists(atPath: $0.path) && $0.deletingLastPathComponent() == backups } == true, model.backupError ?? "")
        try? Data("link later".utf8).write(to: saves.appending(path: Game.ages.saveFileName))
        if let zip { await model.restoreSaves(profile, from: zip) }
        check("Restore puts the backup back", (try? String(contentsOf: saves.appending(path: Game.ages.saveFileName), encoding: .utf8)) == "link", model.backupError ?? "")
        model.delete(profile, keepSaves: false)
        check("deleting a profile deletes its backups", !fm.fileExists(atPath: backups.path))
        model.backupMessage = nil
        model.backupError = nil
    }

    private static func checkProblemReport(model: AppModel) async {
        let fm = FileManager.default
        let game = DataFolder.url.appending(path: "Report Test", directoryHint: .isDirectory)
        try? fm.createDirectory(at: game, withIntermediateDirectories: true)
        for name in ["bindings.cfg", "crash_report_1.json", "oracle_of_ages_rom.c"] { try? Data(name.utf8).write(to: game.appending(path: name)) }
        model.lastGameFailure = GameFailure(profile: UUID(), log: SeedData.gameLog(), status: 134, pid: 1, gameFolder: game, newCrashFiles: ["crash_report_1.json"])
        let zip = await model.reportProblem(reveal: false)
        let names = zip.flatMap { try? Zip.names($0) } ?? []
        check("Report a Problem zips the log, crash file and bindings.cfg, never generated C",
              Set(names) == ["about.txt", "2026-12-04T20-15-00.log", "bindings.cfg", "crash_report_1.json"], names.joined(separator: ", "))
        if let zip { try? fm.removeItem(at: zip) }
        try? fm.removeItem(at: game)
        model.lastGameFailure = nil
    }

    private static func checkDataFolderMove(model: AppModel) async {
        let fm = FileManager.default
        let profile = Profile(name: "Moving", gameVersion: BuildRecipe.currentVersion, game: .ages)
        model.context.insert(profile)
        try? model.context.save()
        try? fm.createDirectory(at: profile.gameFolder, withIntermediateDirectories: true)
        try? Data("save".utf8).write(to: profile.gameFolder.appending(path: "bindings.cfg"))
        let original = DataFolder.url
        let target = URL(fileURLWithPath: "/tmp/zOracleLauncherPlus-self-move-\(UUID().uuidString)", isDirectory: true)
        try? fm.createDirectory(at: target, withIntermediateDirectories: true)
        await model.moveDataFolder(into: target)
        check("the data folder moves", model.dataMoveError == nil && DataFolder.url.deletingLastPathComponent().path == target.resolvingSymlinksInPath().path, model.dataMoveError ?? DataFolder.url.path)
        await model.moveDataFolder(into: original.deletingLastPathComponent())
        check("the data folder moves back", DataFolder.testLocation == nil, DataFolder.url.path)
        try? fm.removeItem(at: target)
        try? fm.removeItem(at: profile.folder)
        model.context.delete(profile)
        try? model.context.save()
        model.dataMoveError = nil
    }
}
