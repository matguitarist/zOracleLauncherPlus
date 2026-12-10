import AchievementsKitUI
import FileKit
import SwiftUI
import zOracleLauncherPlusKit

extension AchievementsLibrary<Game> {
    nonisolated static let storage = AchievementsAccountStore.Storage(keychainService: "com.mathieuares.zoraclelauncherplus.retroachievements")

    /// Each game's achievements by its USA ROM's MD5. A test run keeps the sign-in in memory, never asks the site
    /// and draws no badges.
    static func oracle() -> AchievementsLibrary<Game> {
        let storage = Store.isOverridden
            ? AchievementsAccountStore.Storage(keychain: .inMemory(service: "zOracleLauncherPlus.achievements.test"),
                                               defaultsSuite: "zOracleLauncherPlus.achievements.test")
            : Self.storage
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let agent = RetroAchievementsClient.userAgent(app: "zOracleLauncherPlus", version: version)
        let store = AchievementsAccountStore(storage: storage, client: RetroAchievementsClient(userAgent: agent))
        return AchievementsLibrary(store: store, fetches: !Store.isOverridden) { $0.retroAchievementsHash }
    }

    /// The app's own words around the kit's row and sheet.
    static func words(_ game: Game) -> AchievementsWords {
        AchievementsWords(
            gameName: game.name,
            note: String(localized: "Unlocks in softcore, from any emulator. Earning them in this game comes in a later version."),
            title: String(localized: "\(game.name) Achievements"),
            help: String(localized: "Show \(game.name)'s achievements on RetroAchievements")
        )
    }

    /// The app's Space and Radius tokens; no badges fetched in a test run.
    static var appearance: AchievementsAppearance {
        var look = AchievementsAppearance()
        look.spacing.xs = Space.xs
        look.spacing.sm = Space.sm
        look.spacing.md = Space.md
        look.spacing.lg = Space.lg
        look.badgeCornerRadius = Radius.control
        look.loadsBadges = !Store.isOverridden
        return look
    }
}

enum SeedAchievements {
    static var all: [Game: AchievementProgress] {
        Dictionary(uniqueKeysWithValues: Game.allCases.map { ($0, progress(for: $0)) })
    }

    static func progress(for game: Game) -> AchievementProgress {
        .sample(title: game.name, achievements: [
            ("Awakening", "Receive your wooden sword", 5),
            ("First Essence", "Clear the first dungeon", 10),
            ("Ring Collector", "Appraise your first magic ring", 10),
            ("Unscathed", "Defeat a dungeon boss without taking damage", 25),
            ("Linked Hero", "Complete a linked quest", 50),
        ], unlocked: [1, 2])
    }
}

struct AchievementsSettingsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        AchievementsSignInSection(store: model.achievements.store) {
            Text("Shows each game's achievements and what you've unlocked on its page. Your password is only sent to retroachievements.org to sign in; the token it gives back is kept in the Keychain.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
