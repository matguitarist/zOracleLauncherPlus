import ArchiveKit
import Foundation

/// Zipped copies of a profile's `saves/` folder, and restoring one, through ArchiveKit's `BackupFolder`.
public enum SaveBackup {
    public typealias Backup = BackupFolder.Backup

    public enum Failure: Error, Equatable, Sendable {
        case noSaves
        case notABackup
        case failed(String)
    }

    public static func saves(game: URL) -> URL {
        game.appending(path: "saves", directoryHint: .isDirectory)
    }

    static func backups(in folder: URL) -> BackupFolder {
        BackupFolder(root: folder, disposal: .delete)
    }

    @discardableResult
    public static func backup(saves: URL, into folder: URL, profileName: String, label: String? = nil, date: Date = .now) async throws(Failure) -> URL {
        var name = ProfileName.dated(profileName, date: date)
        if let label { name += " (\(label))" }
        do {
            return try await backups(in: folder).backUp(from: saves, name: name, date: date, macMetadata: false).url
        } catch ArchiveError.nothingToBackUp {
            throw .noSaves
        } catch {
            throw .failed("\(error)")
        }
    }

    public static func list(in folder: URL) -> [Backup] {
        backups(in: folder).list()
    }

    public static func restore(_ zip: URL, into saves: URL) async throws(Failure) {
        let backups = backups(in: zip.deletingLastPathComponent())
        guard let backup = try? backups.backup(at: zip) else { throw .notABackup }
        do {
            try await backups.restore(backup, into: saves, accept: { isSaveFolder($0) })
        } catch ArchiveError.notABackup, ArchiveError.unsafeEntry {
            throw .notABackup
        } catch {
            throw .failed("\(error)")
        }
    }

    static func isSaveFolder(_ folder: URL) -> Bool {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).map { $0.lowercased() }
        return names.contains { $0.hasSuffix(".sav") || $0.hasSuffix(".srm") || $0.hasSuffix(".srm.bak") }
    }
}
