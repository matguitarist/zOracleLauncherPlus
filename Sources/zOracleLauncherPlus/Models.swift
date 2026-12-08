import AppShellUpdates
import FileKit
import Foundation
import SwiftData
import zOracleLauncherPlusKit

/// One built, playable copy of Oracle of Ages or Oracle of Seasons with its own saves and `bindings.cfg`.
@Model
final class Profile {
    var name: String
    var gameVersion: String
    var installedAt: Date = Date.now
    var lastPlayedAt: Date?
    var playTime: Double = 0
    var uuid: UUID = UUID()
    var gameRaw: String = Game.ages.rawValue

    init(name: String, gameVersion: String, game: Game = .ages) {
        self.name = name
        self.gameVersion = gameVersion
        gameRaw = game.rawValue
    }

    var game: Game { Game(rawValue: gameRaw) ?? .ages }

    var folder: URL { DataFolder.profiles.appending(path: uuid.uuidString, directoryHint: .isDirectory) }
    var gameFolder: URL { folder.appending(path: "game", directoryHint: .isDirectory) }
    var executable: URL { gameFolder.appending(path: game.executableName) }
    var savesFolder: URL { gameFolder.appending(path: "saves", directoryHint: .isDirectory) }
    var saveFile: URL { savesFolder.appending(path: game.saveFileName) }
}

/// The player's own `.gbc` ROM, checked and remembered where it is. Never copied.
@Model
final class RomSource {
    var path: String
    var bookmark: Data?
    var kindRaw: String
    var member: String
    var sha1: String
    var checkedAt: Date = Date.now
    var gameRaw: String = Game.ages.rawValue

    init(rom: ROMCheck.ROM) {
        gameRaw = rom.game.rawValue
        path = rom.url.path
        bookmark = try? rom.url.bookmarkData(options: .minimalBookmark)
        kindRaw = rom.kind.rawValue
        member = rom.member
        sha1 = rom.sha1
    }

    var url: URL {
        if let bookmark {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale) { return resolved }
        }
        return URL(fileURLWithPath: path)
    }

    var name: String { url.lastPathComponent }
    var game: Game { Game(rawValue: gameRaw) ?? .ages }
    var rom: ROMCheck.ROM { ROMCheck.ROM(url: url, game: game, kind: ROMCheck.Kind(rawValue: kindRaw) ?? .file, member: member, sha1: sha1) }
}

extension FolderMove.Failure {
    @MainActor var message: String {
        switch self {
        case .destinationExists(let name):
            String(localized: "That folder already has an item named “\(name)”. Choose another folder.")
        case .insideItself:
            String(localized: "Choose a folder outside the current data folder.")
        case .notEnoughSpace(let needed, let available):
            String(localized: "Not enough space: the data needs \(needed.formatted(.byteCount(style: .file).locale(.app))), the disk has \(available.formatted(.byteCount(style: .file).locale(.app))) free.")
        case .copyFailed:
            String(localized: "Unable to move the data. The old folder is unchanged.")
        case .verifyFailed(let path):
            String(localized: "The copy doesn't match the original (\(path)). The old folder is unchanged.")
        }
    }
}

enum WelcomeState: Equatable {
    case empty
    case checking(String)
    case failed(ROMCheck.Problem, String)
    case ready
}

extension ROMCheck.Problem {
    var message: String {
        switch self {
        case .notROM: String(localized: "This isn't a Game Boy Color ROM. Choose a .gbc, .zip or .7z file.")
        case .unreadable: String(localized: "Unable to read this file. It may be damaged.")
        case .archiveWithoutROM: String(localized: "This archive has no .gbc file in it.")
        case .archiveWithSeveralROMs: String(localized: "This archive holds more than one ROM. Choose a zip with only the game's ROM.")
        case .wrongSize: String(localized: "This file is the wrong size for an Oracle of Ages or Oracle of Seasons ROM.")
        case .otherGame(let title): String(localized: "This is the ROM of “\(title)”, not Oracle of Ages or Oracle of Seasons.")
        case .otherVersion(let game): String(localized: "This ROM isn't the supported version. Oracle Launcher Plus needs \(game.romName).")
        case .patched: String(localized: "This ROM has been patched. Use an unmodified copy.")
        }
    }
}
