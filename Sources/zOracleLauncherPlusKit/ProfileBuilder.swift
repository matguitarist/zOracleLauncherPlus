import Foundation

/// Puts a freshly built game into a profile: `<profiles>/<id>/game/` holds the binary and SDL2 dylib,
/// `<profiles>/<id>/profile.json` records what it was built from.
public enum ProfileBuilder {
    public enum Failure: Error, Equatable, Sendable {
        case missingExecutable
        case copyFailed(String)
    }

    public struct Info: Codable, Equatable, Sendable {
        public var version: String
        public var installedAt: Date
        public var romSHA1: String
        public var game: String?

        public init(game: Game? = nil, version: String, installedAt: Date = .now, romSHA1: String) {
            self.game = game?.rawValue
            self.version = version
            self.installedAt = installedAt
            self.romSHA1 = romSHA1
        }

        public static func read(from profile: URL) -> Info? {
            guard let data = try? Data(contentsOf: profile.appending(path: "profile.json")) else { return nil }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try? decoder.decode(Info.self, from: data)
        }

        func write(to profile: URL) throws {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(self).write(to: profile.appending(path: "profile.json"), options: .atomic)
        }
    }

    @discardableResult
    public static func install(build: URL, executable: String, profile: URL, info: Info) throws(Failure) -> URL {
        let fm = FileManager.default
        let binary = build.appending(path: executable)
        guard fm.isExecutableFile(atPath: binary.path) else { throw .missingExecutable }
        let staging = profile.deletingLastPathComponent().appending(path: profile.lastPathComponent + ".partial", directoryHint: .isDirectory)
        try? fm.removeItem(at: staging)
        var finished = false
        defer { if !finished { try? fm.removeItem(at: staging) } }
        let game = staging.appending(path: "game", directoryHint: .isDirectory)
        do {
            try fm.createDirectory(at: game, withIntermediateDirectories: true)
            try fm.copyItem(at: binary, to: game.appending(path: executable))
            for library in (try fm.contentsOfDirectory(atPath: build.path)) where library.hasSuffix(".dylib") {
                try fm.copyItem(at: build.appending(path: library), to: game.appending(path: library))
            }
            try fm.createDirectory(at: game.appending(path: "saves", directoryHint: .isDirectory), withIntermediateDirectories: true)
            try info.write(to: staging)
            // Swapped in one step, so a failure keeps the old profile whole; never remove it first (removeItem
            // stops halfway at a file it can't delete, after the saves have gone).
            if fm.fileExists(atPath: profile.path) {
                // The old profile is kept aside until the swap is done, then deleted as far as it can be:
                // a file that can't go stays in "<name>.old", never in the new profile.
                let old = profile.deletingLastPathComponent().appending(path: profile.lastPathComponent + ".old", directoryHint: .isDirectory)
                try? fm.removeItem(at: old)
                _ = try fm.replaceItemAt(profile, withItemAt: staging, backupItemName: old.lastPathComponent, options: .withoutDeletingBackupItem)
                try? fm.removeItem(at: old)
            } else {
                try fm.moveItem(at: staging, to: profile)
            }
        } catch {
            throw .copyFailed("\(error)")
        }
        finished = true
        return profile.appending(path: "game", directoryHint: .isDirectory)
    }

    /// Rebuild in place: swaps the new executable and dylibs into an existing profile's `game/`,
    /// keeping `saves/` and `bindings.cfg` untouched.
    @discardableResult
    public static func update(build: URL, executable: String, profile: URL, info: Info) throws(Failure) -> URL {
        let fm = FileManager.default
        let binary = build.appending(path: executable)
        guard fm.isExecutableFile(atPath: binary.path) else { throw .missingExecutable }
        let game = profile.appending(path: "game", directoryHint: .isDirectory)
        let staging = profile.appending(path: "game.partial", directoryHint: .isDirectory)
        let old = profile.appending(path: "game.old", directoryHint: .isDirectory)
        try? fm.removeItem(at: staging)
        try? fm.removeItem(at: old)
        defer { try? fm.removeItem(at: staging) }
        var names: [String] = []
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            try fm.copyItem(at: binary, to: staging.appending(path: executable))
            names.append(executable)
            for library in (try fm.contentsOfDirectory(atPath: build.path)) where library.hasSuffix(".dylib") {
                try fm.copyItem(at: build.appending(path: library), to: staging.appending(path: library))
                names.append(library)
            }
            try fm.createDirectory(at: old, withIntermediateDirectories: true)
            try fm.createDirectory(at: game.appending(path: "saves", directoryHint: .isDirectory), withIntermediateDirectories: true)
        } catch {
            throw .copyFailed("\(error)")
        }
        var swapped: [String] = []
        do {
            for name in names {
                let current = game.appending(path: name)
                if fm.fileExists(atPath: current.path) { try fm.moveItem(at: current, to: old.appending(path: name)) }
                swapped.append(name)
                try fm.moveItem(at: staging.appending(path: name), to: current)
            }
            try info.write(to: profile)
        } catch {
            for name in swapped {
                let current = game.appending(path: name), previous = old.appending(path: name)
                if fm.fileExists(atPath: previous.path) {
                    try? fm.removeItem(at: current)
                    try? fm.moveItem(at: previous, to: current)
                }
            }
            try? fm.removeItem(at: old)
            throw .copyFailed("\(error)")
        }
        try? fm.removeItem(at: old)
        return game
    }

    public static func isQuarantined(_ file: URL) -> Bool {
        getxattr(file.path, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) >= 0
    }
}
