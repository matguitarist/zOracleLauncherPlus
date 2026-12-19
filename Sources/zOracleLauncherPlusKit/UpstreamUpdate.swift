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
