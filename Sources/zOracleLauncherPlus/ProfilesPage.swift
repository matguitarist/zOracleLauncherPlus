import AppKit
import SwiftData
import SwiftUI
import zOracleLauncherPlusKit

extension DataFolder {
    static var keptSaves: URL { url.appending(path: "Kept Saves", directoryHint: .isDirectory) }
}

extension AppModel {
    func isBusy(_ profile: Profile) -> Bool {
        install != nil || game?.profileID == profile.uuid
    }

    func rename(_ profile: Profile, to name: String) {
        let clean = ProfileName.clean(name, fallback: profile.game.name)
        guard clean != profile.name else { return }
        log.post(.info, "Renamed \(profile.name) to \(clean)", source: "Profiles")
        profile.name = clean
        try? context.save()
    }

    func startDuplicate(_ profile: Profile) {
        Task { _ = await duplicate(profile) }
    }

    @discardableResult
    func duplicate(_ profile: Profile) async -> Profile? {
        guard !duplicating, !isBusy(profile) else { return nil }
        duplicating = true
        defer { duplicating = false }
        profileMessage = nil
        let uuid = UUID()
        let from = profile.folder
        let to = DataFolder.profiles.appending(path: uuid.uuidString, directoryHint: .isDirectory)
        let failure = await Task.detached(priority: .userInitiated) { () -> String? in
            do { try ProfileFiles(.oracle).duplicate(from, to: to); return nil } catch { return error.localizedDescription }
        }.value
        if let failure {
            log.post(.error, "Unable to duplicate \(profile.name): \(failure)", source: "Profiles")
            profileMessage = .failed(String(localized: "Unable to duplicate \(profile.name). \(failure)"))
            return nil
        }
        let copy = Profile(
            name: ProfileName.copy(of: profile.name, existing: profiles.map(\.name), suffix: String(localized: "Copy")),
            gameVersion: profile.gameVersion,
            game: profile.game
        )
        copy.uuid = uuid
        context.insert(copy)
        try? context.save()
        selection = uuid
        log.post(.info, "Duplicated \(profile.name) as \(copy.name)", source: "Profiles")
        return copy
    }

    func reveal(_ profile: Profile) {
        NSWorkspace.shared.activateFileViewerSelecting([profile.folder])
    }

    func delete(_ profile: Profile, keepSaves: Bool) {
        guard !isBusy(profile) else { return }
        let fm = FileManager.default
        profileMessage = nil
        let name = profile.name
        if keepSaves, ProfileFiles(.oracle).hasSaves(game: profile.gameFolder) {
            let wanted = DataFolder.keptSaves.appending(path: ProfileName.dated(name, date: .now), directoryHint: .isDirectory)
            do {
                // A folder kept earlier under the same name stays; these saves go into "<name> 2".
                let kept = try ProfileFiles(.oracle).keepSaves(game: profile.gameFolder, in: wanted)
                let backups = DataFolder.backups(for: profile.uuid)
                if fm.fileExists(atPath: backups.path) { try? fm.moveItem(at: backups, to: kept.appending(path: "Backups", directoryHint: .isDirectory)) }
                profileMessage = .kept(name: name, folder: kept)
            } catch {
                log.post(.error, "Unable to keep the saves of \(name): \(error.localizedDescription)", source: "Profiles")
                profileMessage = .failed(String(localized: "Unable to keep the saves of \(name). Nothing was deleted."))
                return
            }
        }
        try? fm.removeItem(at: profile.folder)
        try? fm.removeItem(at: GameRunner.logFolder(for: profile))
        try? fm.removeItem(at: DataFolder.backups(for: profile.uuid))
        if lastGameFailure?.profile == profile.uuid { lastGameFailure = nil }
        log.post(.info, keepSaves ? "Deleted \(name), saves kept" : "Deleted \(name) and its saves", source: "Profiles")
        let wasSelected = currentProfile?.uuid == profile.uuid
        context.delete(profile)
        try? context.save()
        if wasSelected { selection = currentProfile?.uuid }
    }
}

/// Every profile with its version and play stats (S-032), in LauncherKitUI's table. Double-click plays it.
struct ProfilesPage: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Profile.installedAt, order: .reverse) private var profiles: [Profile]

    var body: some View {
        @Bindable var model = model
        ProfilesTable(profiles, current: model.currentProfile?.uuid, message: $model.profileMessage,
                      extra: .init(String(localized: "Game")) { $0.game.name },
                      emptySymbol: SidebarItem.profiles.symbol,
                      emptyMessage: String(localized: "Build a game from its Play page."),
                      select: { profile in model.activeGame = profile.game; model.selection = profile.uuid },
                      play: { profile in
                          model.selection = profile.uuid
                          model.sidebar = SidebarItem(profile.game)
                      }) { profile in
            ProfileActions(profile: profile)
        }
    }
}

struct ProfileActions: View {
    @Environment(AppModel.self) private var model
    let profile: Profile

    var body: some View {
        let busy = model.isBusy(profile)
        Button("Rename…") { model.renameTarget = profile }
        Button("Duplicate") { model.startDuplicate(profile) }
            .disabled(busy || model.duplicating)
        Button("Show in Finder") { model.reveal(profile) }
        Button("Rebuild") { model.selection = profile.uuid; model.sidebar = SidebarItem(profile.game); model.startInstall(rebuilding: profile) }
            .disabled(busy || model.isPlaying || model.rom(for: profile.game) == nil)
        Divider()
        Button("Back Up Saves") { model.startBackup(profile) }
            .disabled(model.backingUp)
        Button("Saves…") { model.backupsFor = profile }
        Divider()
        Button("Delete…", role: .destructive) { model.deleteTarget = profile }
            .disabled(busy)
    }
}

/// The Saves sheet, and LauncherKitUI's Rename and Delete dialogs, so the menu bar and the Profiles page share them.
struct ProfileDialogs: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model
        return content
            .sheet(item: $model.backupsFor, onDismiss: { model.backupMessage = nil; model.backupError = nil }) { profile in
                SavesSheet(profile: profile)
            }
            .profileDialogs(rename: $model.renameTarget, delete: $model.deleteTarget,
                            onRename: { model.rename($0, to: $1) },
                            onDelete: { model.delete($0, keepSaves: $1) })
    }
}

extension Profile: LauncherProfile {}
