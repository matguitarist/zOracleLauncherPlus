import DownloadKit
import Foundation
import LauncherKit
import LauncherKitUI
import SwiftUI
import zOracleLauncherPlusKit

extension AppModel {
    static let offersTestBuildsKey = "offersTestBuilds"

    func checkForUpstreamUpdate(force: Bool = false) async {
        guard !Store.isOverridden, !checkingUpstream else { return }
        guard force || UpdateSchedule.isDue(lastCheck: upstreamState?.checkedAt) else { return }
        checkingUpstream = true
        defer { checkingUpstream = false }
        upstreamCheckError = nil
        do {
            var cache = UpdateSchedule.readCache([String: [ChangeEntry]].self, from: DataFolder.changelogCache) ?? [:]
            let result = try await BranchUpdateCheck.fetch(
                repo: BuildRecipe.upstream, pinnedCommit: BuildRecipe.pinnedCommit, cache: &cache)
            upstreamState = result
            try? UpdateSchedule.writeCache(result, to: DataFolder.upstreamCache)
            try? UpdateSchedule.writeCache(cache, to: DataFolder.changelogCache)
            log.post(.info, "Latest oracle-recompiled commit: \(result.head.shortSHA)", source: "Updates")
        } catch {
            let message = (error as? DownloadError)?.localizedDescription ?? error.localizedDescription
            upstreamCheckError = message
            log.post(.warning, "Couldn't check oracle-recompiled for updates: \(message)", source: "Updates")
        }
    }

    func hasUpstreamUpdate(for profile: Profile) -> Bool {
        upstreamState?.hasUpdate(for: profile.gameVersion, pinnedCommit: BuildRecipe.pinnedCommit) ?? false
    }
}

/// Upstream commits newer than the tested recipe, on the Play page: Update when test builds are on, What's New otherwise.
struct UpstreamUpdateView: View {
    @Environment(AppModel.self) private var model
    let profile: Profile
    let upstream: BranchUpdateState

    var body: some View {
        BranchUpdateBanner(
            engine: BuildRecipe.upstream.repo,
            state: upstream,
            installedVersion: profile.gameVersion,
            offersTestBuilds: model.offersTestBuilds,
            repo: BuildRecipe.upstream,
            disabledReason: disabledReason,
            accent: Palette.accent,
            accentText: Palette.accentText,
            onAccent: Palette.onAccent
        ) {
            model.startInstall(rebuilding: profile, upstreamCommit: upstream.head.sha)
        }
    }

    private var disabledReason: String? {
        if model.rom(for: profile.game) == nil { return String(localized: "Choose the ROM first") }
        if model.isPlaying { return String(localized: "Quit the game to update") }
        return model.install == nil ? nil : String(localized: "Wait for the build to finish")
    }
}
