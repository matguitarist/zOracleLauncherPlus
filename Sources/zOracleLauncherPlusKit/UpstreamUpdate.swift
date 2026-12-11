import DownloadKit
import Foundation
@_exported import LauncherKit

extension BuildRecipe {
    /// Upstream recomp repository tracked for new commits and changelogs.
    public static let upstream = UpstreamRepo(owner: "sp00nznet", repo: "oracle-recompiled")

    /// Pinned commit SHA of `oracle-recompiled` in the tested recipe.
    public static var pinnedCommit: String {
        sharedSources.first { $0.path.isEmpty }?.commit ?? ""
    }

    /// VersionChanges representation of this tested recipe for `LauncherKitUI.WhatsNewSheet`.
    public var recipeChanges: VersionChanges {
        VersionChanges(tag: version, notes: notes.isEmpty ? nil : notes, page: Self.upstream.commitURL(Self.pinnedCommit))
    }

    /// Returns a copy of this recipe pointing `oracle-recompiled` at `commit` (for optional test builds).
    public func withUpstreamCommit(_ commit: String) -> BuildRecipe {
        var copy = self
        copy.version = "upstream-\(commit.prefix(7))"
        copy.sources = sources.map { source in
            guard source.path.isEmpty else { return source }
            var updated = source
            updated.commit = commit
            return updated
        }
        return copy
    }
}

/// Cached result of checking `oracle-recompiled` on GitHub for commits newer than the tested recipe.
public struct UpstreamCheckState: Codable, Equatable, Sendable {
    public var head: UpstreamRepo.BranchHead
    public var changes: VersionChanges?
    public var checkedAt: Date

    public init(head: UpstreamRepo.BranchHead, changes: VersionChanges?, checkedAt: Date = .now) {
        self.head = head
        self.changes = changes
        self.checkedAt = checkedAt
    }

    /// True when upstream `main` has moved past both the tested recipe's pinned commit and the profile's built version.
    public func hasUpdate(for installedVersion: String) -> Bool {
        guard !head.sha.isEmpty, head.sha != BuildRecipe.pinnedCommit else { return false }
        return installedVersion != "upstream-\(head.shortSHA)"
    }
}

/// Checks `sp00nznet/oracle-recompiled` for commits newer than `BuildRecipe.pinnedCommit`.
public enum UpstreamCheck {
    public static func fetch(
        cache: inout [String: [ChangeEntry]],
        options: DownloadOptions = DownloadOptions(),
        now: Date = .now
    ) async throws -> UpstreamCheckState {
        let head = try await BuildRecipe.upstream.latestCommit(options: options)
        let changes = await UpstreamChangelog.commitChanges(
            repo: BuildRecipe.upstream,
            installedCommit: BuildRecipe.pinnedCommit,
            latestCommit: head.sha,
            latestDate: head.date,
            isPrerelease: true,
            cache: &cache
        )
        return UpstreamCheckState(head: head, changes: changes, checkedAt: now)
    }
}
