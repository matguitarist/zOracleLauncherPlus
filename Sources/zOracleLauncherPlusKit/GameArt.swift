import CoreGraphics
import Foundation
import LauncherKit
import PictureKit

public typealias GameArt = LauncherKit.GameArt

public extension GameArt {
    /// Where front-ends keep Game Boy Color media in the player's home folder.
    static func standardRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        standardRoots(
            systems: ["gbc"],
            retroArchSystems: ["Nintendo - Game Boy Color"],
            home: home
        )
    }

    static func names(for game: Game, romFile: String?) -> [String] {
        candidateNames(romFiles: romFile.map { [$0] } ?? [], releaseNames: game.releaseNames)
    }

    static func find(for game: Game, romFile: String?, in roots: [URL]) -> GameArt {
        find(
            romFiles: romFile.map { [$0] } ?? [],
            releaseNames: game.releaseNames,
            in: roots,
            imageExtensions: PictureFile.imageExtensions
        )
    }

    static func image(at url: URL, maxPixels: Int) -> CGImage? {
        Pictures.thumbnail(at: url, maxPixels: maxPixels)
    }
}
