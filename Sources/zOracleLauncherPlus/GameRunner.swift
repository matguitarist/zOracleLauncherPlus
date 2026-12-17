import AppKit
import ProcessKit
import SwiftData
import zOracleLauncherPlusKit

/// Starts and watches a built Oracle game for one profile.
@MainActor
final class GameRunner {
    let profileID: UUID
    let startedAt = Date.now
    let log: URL
    private let process: Shell.RunningCommand
    private(set) var stoppedByUser = false
    let gameFolder: URL
    let crashFilesBefore: Set<String>
    private(set) var pid: Int32 = 0

    static func logFolder(for profile: Profile) -> URL {
        DataFolder.url.appending(path: "Logs/\(profile.uuid.uuidString)", directoryHint: .isDirectory)
    }

    enum StartError: Error, Equatable {
        case gameMissing, rom(GameLaunch.ROMProblem), couldNotStart(String)

        var needsROM: Bool { if case .rom(let problem) = self { problem != .unwritable } else { false } }

        var message: String {
            switch self {
            case .gameMissing: String(localized: "The game files of this profile are missing. Build the game again.")
            case .rom(.missing): String(localized: "Your ROM can't be found. If it was moved or deleted, choose it again.")
            case .rom(.changed): String(localized: "Your ROM has changed since it was checked. Choose it again.")
            case .rom(.unwritable): String(localized: "Unable to prepare your ROM for the build. There may not be enough space on the disk.")
            case .couldNotStart(let reason): String(localized: "Unable to start the game: \(reason)")
            }
        }
    }

    init(
        profile: Profile,
        extraArguments: [String] = [],
        environment extra: [String: String] = [:],
        onExit: @escaping @MainActor (Int32) -> Void
    ) async throws(StartError) {
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: profile.executable.path) else { throw .gameMissing }

        let logs = Self.logFolder(for: profile)
        try? fm.createDirectory(at: logs, withIntermediateDirectories: true)
        Self.pruneLogs(in: logs, keep: 4)
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: "-")
        log = logs.appending(path: "\(stamp).log")
        fm.createFile(atPath: log.path, contents: nil)
        profileID = profile.uuid
        gameFolder = profile.gameFolder
        crashFilesBefore = GameReport.report.crashFiles(in: profile.gameFolder)

        try? fm.createDirectory(at: profile.savesFolder, withIntermediateDirectories: true)
        let options = Shell.Options(directory: profile.gameFolder, environment: extra, stdout: .file(log), stderr: .merged)
        do {
            process = try Shell.start(
                profile.executable.path,
                GameLaunch.arguments(saveDirectory: profile.savesFolder, extra: extraArguments),
                options: options
            ) { output in
                let status = output.signal ?? output.status
                Task { @MainActor in onExit(status) }
            }
        } catch {
            throw .couldNotStart(error.localizedDescription)
        }
        pid = process.pid
    }

    var isRunning: Bool { process.isRunning }

    func stop() {
        stoppedByUser = true
        process.stop()
    }

    static func pruneLogs(in folder: URL, keep: Int) {
        let fm = FileManager.default
        let logs = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "log" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in logs.dropFirst(keep) { try? fm.removeItem(at: old) }
    }
}

extension AppModel {
    var isPlaying: Bool { playStartedAt != nil || startingGame }

    func play(extraArguments: [String] = [], environment: [String: String] = [:]) async {
        guard game == nil, !startingGame, install == nil, let profile = currentProfile else { return }
        startingGame = true
        defer { startingGame = false }
        playFailure = nil
        lastGameFailure = nil
        log.post(.info, "Starting \(profile.name) (\(profile.gameVersion)) from \(profile.gameFolder.path)", source: "Play")
        // The buttons of the controller in use. Failing that, the game starts with the last ones.
        do {
            try GBBindings.prepareLaunch(game: profile.gameFolder, controller: controllers.current)
        } catch {
            log.post(.error, "Unable to set the controller's buttons: \(error.localizedDescription)", source: "Play")
        }
        do {
            game = try await GameRunner(profile: profile, extraArguments: extraArguments, environment: environment) { [weak self] status in
                self?.gameEnded(status: status)
            }
        } catch {
            log.post(.error, "\(error.message) (\(error))", source: "Play")
            playFailure = error
        }
    }

    func stopGame() {
        if game != nil { log.post(.info, "Stop", source: "Play") }
        game?.stop()
    }

    private func gameEnded(status: Int32) {
        guard let game else { return }
        let profiles = (try? context.fetch(FetchDescriptor<Profile>())) ?? []
        if let profile = profiles.first(where: { $0.uuid == game.profileID }) {
            profile.playTime += Date.now.timeIntervalSince(game.startedAt)
            profile.lastPlayedAt = .now
            try? context.save()
        }
        let crashFiles = GameReport.report.crashFiles(in: game.gameFolder)
        if ProblemReport.isFailure(status: status, stoppedByUser: game.stoppedByUser, crashFilesBefore: game.crashFilesBefore, after: crashFiles) {
            lastGameFailure = GameFailure(
                profile: game.profileID,
                log: game.log,
                status: status,
                pid: game.pid,
                gameFolder: game.gameFolder,
                newCrashFiles: crashFiles.subtracting(game.crashFilesBefore).sorted()
            )
        }
        let seconds = Int(Date.now.timeIntervalSince(game.startedAt))
        log.post(
            status == 0 || game.stoppedByUser ? .info : .error,
            "The game ended after \(seconds) s with status \(status)\(game.stoppedByUser ? " (stopped)" : ""). Log: \(game.log.path)",
            source: "Play"
        )
        self.game = nil
    }
}

struct GameFailure: Equatable {
    var profile: UUID
    var log: URL
    var status: Int32
    var pid: Int32
    var gameFolder: URL
    var newCrashFiles: [String]
}

struct LogSheetItem: Identifiable, Equatable {
    var log: URL
    var profileName: String
    var id: URL { log }
}

extension AppModel {
    func showGameLog() {
        guard let failure = lastGameFailure else { return }
        let name = currentProfile?.name ?? activeGame.name
        logSheet = LogSheetItem(log: failure.log, profileName: name)
    }

    static var reportFolder: URL {
        Store.isOverridden ? DataFolder.url.appending(path: "Reports", directoryHint: .isDirectory) : URL.desktopDirectory
    }

    @discardableResult
    func reportProblem(reveal: Bool = true) async -> URL? {
        guard let failure = lastGameFailure else { return nil }
        let profile = currentProfile
        let files = GameReport.files(game: failure.gameFolder, sessionLog: failure.log)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let about = """
        Oracle Launcher Plus \(version)
        \(profile?.game.port ?? activeGame.port) (\(profile?.game.executableName ?? activeGame.executableName)), recipe \(profile?.gameVersion ?? "?")
        macOS \(ProcessInfo.processInfo.operatingSystemVersionString), arm64
        Exit code: \(failure.status)
        New crash files: \(failure.newCrashFiles.isEmpty ? "none" : failure.newCrashFiles.joined(separator: ", "))
        Date: \(Date.now.formatted(.iso8601))

        What happened, and roughly when:

        """
        let folder = Self.reportFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let zip = try await GameReport.report.makeZip(files: files, about: about, in: folder, game: profile?.game.executableName ?? activeGame.executableName)
            log.post(.info, "Saved a problem report with \(files.count) files: \(zip.path)", source: "Report")
            if reveal { NSWorkspace.shared.activateFileViewerSelecting([zip]) }
            reportError = nil
            return zip
        } catch {
            log.post(.error, "Report a Problem failed: \(error)", source: "Report")
            reportError = error == .nothingToReport
                ? String(localized: "The game left nothing to report.")
                : String(localized: "Unable to save the report. There may not be enough space on the disk.")
            return nil
        }
    }
}
