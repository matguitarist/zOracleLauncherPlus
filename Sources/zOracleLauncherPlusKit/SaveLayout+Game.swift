@_exported import LauncherKit

// Profile names, copying a profile, keeping its saves, and save backups come from LauncherKit.

public extension SaveLayout {
    /// The Oracle games write their battery save as .sav (other emulators' .srm is accepted too) in `saves/`. The
    /// key bindings are kept beside the saves when a profile is deleted. A copy leaves out the build kept for Roll Back
    /// and a rebuild in progress.
    static let oracle = SaveLayout(
        folder: "saves",
        settings: ["bindings.cfg", "controllers.json"],
        isBackup: { names in names.contains { $0.hasSuffix(".sav") || $0.hasSuffix(".srm") || $0.hasSuffix(".srm.bak") } })
}
