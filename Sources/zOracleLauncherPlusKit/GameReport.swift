import Foundation
import LauncherKit

/// What `gb-recompiled` leaves for a problem report, on LauncherKit's ProblemReport and GameLog: its crash files and
/// bindings.cfg, never a ROM or generated C, and its log lines read with its own error words.
public enum GameReport {
    /// LauncherKit's report, also refusing generated `.c` files (the ROM is baked into `oracle_of_<game>_rom.c`).
    public static let report = ProblemReport(excluded: ProblemReport.standardExcluded.union(["c"]))

    /// The session log, then the game folder's crash files and bindings.cfg.
    public static func files(game: URL, sessionLog: URL?) -> [URL] {
        let fm = FileManager.default
        var files: [URL] = []
        if let sessionLog, fm.fileExists(atPath: sessionLog.path) { files.append(sessionLog) }
        for name in ((try? fm.contentsOfDirectory(atPath: game.path)) ?? []).sorted()
        where report.isCrashFile(name) || name == "bindings.cfg" {
            files.append(game.appending(path: name))
        }
        return files.filter(report.mayInclude)
    }

    /// "[SRAM] BLOCKED write …" is an error; "interp" lines from the interpreter fallback are warnings.
    public static let parser = GameLog.Parser(errorWords: GameLog.errorWords + ["blocked"],
                                              warningWords: GameLog.warningWords + ["interp"])
}
