import AchievementsKitUI
import AppKit
import AppTestKit
import LauncherKit
import SwiftUI
import zOracleLauncherPlusKit

enum Snapshot {
    static func sheet() -> NSWindow? { NSApp.windows.first { $0.isSheet && $0.isVisible } }

    static func runIfRequested(model: AppModel, openSettings: OpenSettingsAction) {
        guard let run = SnapshotRun.requested(layoutData: { GridProbes.shared.layoutData(window: $0) }) else { return }
        Task {
            await run.start()
            await run.shootPages(SidebarItem.allCases.map(\.rawValue)) { model.sidebar = SidebarItem(rawValue: $0)! }

            let welcomeStates: [(String, WelcomeState)] = [
                ("welcome", .empty),
                ("welcome-checking", .checking("Oracle of Ages (USA).zip")),
                ("welcome-error", .failed(.patched(.ages), "Oracle of Ages (USA).gbc")),
                ("welcome-wrong", .failed(.otherGame("POKEMON GS"), "Pokemon.gbc")),
                ("welcome-ready", .ready),
            ]
            let savedWelcome = model.welcome
            for (name, state) in welcomeStates {
                await run.shoot(name, settle: .seconds(0.8)) {
                    model.sidebar = .ages
                    model.forceWelcome = true
                    model.welcome = state
                }
            }
            model.welcome = savedWelcome
            model.forceWelcome = false

            var compiling = InstallState()
            compiling.step = .compile
            compiling.compiled = 14
            compiling.compileTotal = 18
            var tools = InstallState()
            tools.missingTools = ["Command Line Tools"]
            tools.failure = GameBuilder.Failure.missingTools(tools.missingTools).message
            var failed = InstallState()
            failed.step = .compile
            failed.failure = GameBuilder.Failure.command(.compile, "").message
            var ready = InstallState()
            ready.step = .setUp
            ready.finishedName = "Oracle of Ages"
            for (name, state) in [("build-progress", compiling), ("build-tools", tools), ("build-failed", failed), ("build-ready", ready)] {
                await run.shoot(name, settle: .seconds(0.8)) {
                    model.sidebar = .ages
                    model.install = state
                }
            }
            model.install = nil

            if let profile = model.currentProfile, run.wantsAny(["play-failed", "log-sheet"]) {
                let log = SeedData.gameLog()
                model.sidebar = .ages
                model.lastGameFailure = GameFailure(profile: profile.uuid, log: log, status: 134, pid: 1, gameFolder: profile.gameFolder, newCrashFiles: [])
                await run.shoot("play-failed", settle: .seconds(0.8))
                if run.wants("log-sheet") {
                    model.showGameLog()
                    await run.forEachAppearance { look in
                        await run.pause(.seconds(1.2))
                        await run.capture("log-sheet", look, window: sheet())
                    }
                    model.logSheet = nil
                    await run.pause(.seconds(0.5))
                }
                model.lastGameFailure = nil
            }

            if run.wants("saves"), let profile = model.currentProfile {
                let saves = SaveLayout.oracle.saves(game: profile.gameFolder)
                try? FileManager.default.createDirectory(at: saves, withIntermediateDirectories: true)
                try? Data(repeating: 1, count: SaveImport.size).write(to: saves.appending(path: Game.ages.saveFileName))
                let folder = DataFolder.backups(for: profile.uuid)
                if SaveBackup(.oracle).list(in: folder).isEmpty {
                    let date = Date.now.addingTimeInterval(-86400)
                    _ = try? await SaveBackup(.oracle).backup(saves: saves, into: folder, profileName: profile.name, label: String(localized: "before restore"), date: date)
                    _ = try? await SaveBackup(.oracle).backup(saves: saves, into: folder, profileName: profile.name)
                }
                model.sidebar = .ages
                model.backupsFor = profile
                model.backupMessage = String(localized: "Backed up as \(SaveBackup(.oracle).list(in: folder).first?.name ?? "").")
                await run.forEachAppearance { look in
                    await run.pause(.seconds(1.2))
                    await run.capture("saves", look, window: sheet())
                }
                model.backupsFor = nil
                await run.pause(.seconds(0.5))
            }

            // New upstream commits: the line that points to the setting, then the card with Update when test builds are on.
            let newCommits = BranchUpdateState(
                head: .init(sha: "0123456789abcdef", date: Date(timeIntervalSince1970: 1_797_000_000), message: "Sample"),
                changes: VersionChanges(tag: "0123456", notes: "- Sample change"))
            for (name, tests) in [("upstream-update", false), ("upstream-update-tests", true)] {
                await run.shoot(name, settle: .seconds(0.8), show: {
                    model.sidebar = .ages
                    model.offersTestBuilds = tests
                    model.upstreamState = newCommits
                }, hide: {
                    model.offersTestBuilds = false
                    model.upstreamState = nil
                })
            }

            await run.shoot("play-running", settle: .seconds(0.8), show: {
                model.sidebar = .ages
                model.playStartedAt = Date.now.addingTimeInterval(-754)
            }, hide: { model.playStartedAt = nil })

            if run.wantsAny(["play-achievements", "achievements-sheet", "settings"]) {
                model.achievements.showSample(SeedAchievements.all)
                await run.shoot("play-achievements", settle: .seconds(0.8), show: { model.sidebar = .ages })
                if run.wants("achievements-sheet") {
                    model.sidebar = .ages
                    model.achievements.shown = .ages
                    await run.forEachAppearance { look in
                        await run.pause(.seconds(1.2))
                        await run.capture("achievements-sheet", look, window: sheet())
                    }
                    model.achievements.shown = nil
                    await run.pause(.seconds(0.5))
                }
            }

            if run.wants("settings") {
                await run.shootSettings(
                    tabs: SettingsTab.allCases.map(\.rawValue),
                    open: { openSettings() },
                    select: { model.settingsTab = SettingsTab(rawValue: $0)! }
                )
            }
            run.finish()
        }
    }
}
