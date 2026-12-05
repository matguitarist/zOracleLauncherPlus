import ArchiveKit
import Foundation

/// Prepares a ROM for building (unpacking `.zip`/`.7z` into a private mode-700 temp folder and deleting it after)
/// and constructs command-line arguments for launching a built Oracle game.
public enum GameLaunch {
    public enum ROMProblem: Error, Equatable, Sendable {
        case missing
        case changed
        case unwritable
    }

    public final class ROMFile: Sendable {
        public let url: URL
        private let temporaryFolder: URL?

        init(url: URL, temporaryFolder: URL?) {
            self.url = url
            self.temporaryFolder = temporaryFolder
        }

        public func discard() {
            if let temporaryFolder {
                try? FileManager.default.removeItem(at: temporaryFolder)
            }
        }
    }

    public static func prepareROM(_ rom: ROMCheck.ROM, root: URL) async throws(ROMProblem) -> ROMFile {
        let fm = FileManager.default
        guard fm.fileExists(atPath: rom.url.path) else { throw .missing }
        switch rom.kind {
        case .file:
            guard let data = try? Data(contentsOf: rom.url, options: .mappedIfSafe),
                  ROMCheck.sha1(of: data) == rom.sha1
            else { throw .changed }
            return ROMFile(url: rom.url, temporaryFolder: nil)
        case .zip, .sevenZip:
            let data: Data
            do {
                data = try await ROMCheck.readMember(rom.member, in: rom.url, kind: rom.kind)
            } catch {
                throw .missing
            }
            guard ROMCheck.sha1(of: data) == rom.sha1 else { throw .changed }
            let folder = root.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            let file = folder.appending(path: rom.game.fileName)
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                try data.write(to: file, options: .atomic)
            } catch {
                try? fm.removeItem(at: folder)
                throw .unwritable
            }
            return ROMFile(url: file, temporaryFolder: folder)
        }
    }

    public static func removeLeftoverROMs(in root: URL) {
        let fm = FileManager.default
        for item in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            try? fm.removeItem(at: item)
        }
    }

    public static func arguments(saveDirectory: URL, extra: [String] = []) -> [String] {
        ["--save-dir", saveDirectory.path] + extra
    }
}
