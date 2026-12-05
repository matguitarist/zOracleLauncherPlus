import Foundation
import LogKit
import ProcessKit

/// Crash detection, problem report zip creation (never including ROMs or generated C), and log parsing for `gb-recompiled`.
public enum GameReport {
    public static func crashFiles(in game: URL) -> Set<String> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: game.path)) ?? []
        return Set(names.filter(isCrashFile))
    }

    static func isCrashFile(_ name: String) -> Bool {
        (name.hasPrefix("crash_report_") && name.hasSuffix(".json")) || (name.hasPrefix("crash_minidump_") && name.hasSuffix(".dmp"))
    }

    public static func isFailure(status: Int32, stoppedByUser: Bool, crashFilesBefore: Set<String>, after: Set<String>) -> Bool {
        if stoppedByUser { return false }
        return status != 0 || !after.subtracting(crashFilesBefore).isEmpty
    }

    public static func files(game: URL, sessionLog: URL?, pid: Int32) -> [URL] {
        let fm = FileManager.default
        var files: [URL] = []
        if let sessionLog, fm.fileExists(atPath: sessionLog.path) { files.append(sessionLog) }
        for name in ((try? fm.contentsOfDirectory(atPath: game.path)) ?? []).sorted()
        where isCrashFile(name) || name == "bindings.cfg" {
            files.append(game.appending(path: name))
        }
        return files.filter { !isROMOrGenerated($0) }
    }

    static func isROMOrGenerated(_ url: URL) -> Bool {
        ["gbc", "gb", "bin", "zip", "7z", "c", "cpp", "h"].contains(url.pathExtension.lowercased())
    }

    public enum Failure: Error, Equatable, Sendable {
        case nothingToReport
        case zipFailed
    }

    public static func makeZip(files: [URL], about: String, in folder: URL, port: String, date: Date = .now) throws(Failure) -> URL {
        let fm = FileManager.default
        guard !files.isEmpty else { throw .nothingToReport }
        let stamp = date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: "-")
        var zip = folder.appending(path: "\(port) report \(stamp).zip")
        var n = 2
        while fm.fileExists(atPath: zip.path) {
            zip = folder.appending(path: "\(port) report \(stamp) \(n).zip")
            n += 1
        }
        let staging = fm.temporaryDirectory.appending(path: "\(port)-report-\(UUID())", directoryHint: .isDirectory)
        defer { try? fm.removeItem(at: staging) }
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            try Data(about.utf8).write(to: staging.appending(path: "about.txt"))
        } catch { throw .zipFailed }
        let output: Shell.Output
        do {
            output = try Shell.runSync(
                "/usr/bin/zip",
                ["-q", "-j", zip.path, staging.appending(path: "about.txt").path] + files.map(\.path),
                options: Shell.Options(stdout: .discard, stderr: .discard)
            )
        } catch { throw .zipFailed }
        guard output.succeeded else {
            try? fm.removeItem(at: zip)
            throw .zipFailed
        }
        return zip
    }

    public static let parser = GameLogParser()

    public static func parseLine(_ line: Substring) -> ParsedLine? {
        let text = line.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        var source = ""
        var message = Substring(text)
        if text.first == "[", let close = text.firstIndex(of: "]") {
            source = String(text[text.index(after: text.startIndex)..<close])
            message = text[text.index(after: close)...].drop { $0 == " " }
        }
        return ParsedLine(time: nil, level: level(of: message), source: source, message: String(message))
    }

    static func level(of message: Substring) -> LogLevel {
        let lower = message.lowercased()
        if ["error", "failed", "fatal", "crash", "blocked", "cannot ", "can't "].contains(where: lower.contains) { return .error }
        if ["warning", "warn:", "interp"].contains(where: lower.contains) { return .warning }
        return .info
    }
}

public struct GameLogParser: LogParser {
    public func parse(_ text: String) -> LogDocument {
        var entries: [LogEntry] = []
        LogLines.forEach(in: text) { line in
            guard let parsed = GameReport.parseLine(line) else { return }
            entries.append(LogEntry(id: entries.count, time: "00:00:00", level: parsed.level, source: parsed.source, message: parsed.message))
        }
        return LogDocument(entries: entries)
    }
}
