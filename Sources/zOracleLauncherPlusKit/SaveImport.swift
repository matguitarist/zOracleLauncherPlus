import Foundation

/// A 32 KiB battery save from another Game Boy Color emulator, imported into a profile.
public enum SaveImport {
    /// Both Oracle of Ages and Oracle of Seasons use 32 KiB battery SRAM (`0x03` at header `0x0149`).
    public static let size = 32_768

    public enum Problem: Error, Equatable, Sendable {
        case unreadable
        case wrongSize(Int)
    }

    public static func read(_ url: URL, size: Int = SaveImport.size) throws(Problem) -> Data {
        guard let data = try? Data(contentsOf: url) else { throw .unreadable }
        guard data.count == size else { throw .wrongSize(data.count) }
        return data
    }

    public static func install(_ data: Data, as saveFile: URL) throws {
        try FileManager.default.createDirectory(at: saveFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: saveFile, options: .atomic)
    }

    /// Discovers matching 32 KiB `.sav` / `.srm` saves next to the ROM and in standard GBC emulator folders.
    public static func candidates(for game: Game, rom: URL?, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        var folders: [URL] = []
        if let rom { folders.append(rom.deletingLastPathComponent()) }
        folders += [
            "Emulation/Saves/gbc",
            "ES-DE/saves/gbc",
            "Library/Application Support/RetroArch/saves",
            "Library/Application Support/RetroArch/saves/Gambatte",
            "Library/Application Support/RetroArch/saves/SameBoy",
            "Library/Application Support/OpenEmu/Gambatte/Battery Saves",
            "Library/Application Support/OpenEmu/SameBoy/Battery Saves",
        ].map { home.appending(path: $0, directoryHint: .isDirectory) }
        let names = GameArt.names(for: game, romFile: rom?.lastPathComponent)
        let fm = FileManager.default
        var found: [URL] = []
        for folder in folders {
            for name in names {
                for ext in ["srm", "sav"] {
                    let file = folder.appending(path: "\(name).\(ext)")
                    let size = (try? fm.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.intValue
                    if size == game.saveSize, !found.contains(file) { found.append(file) }
                }
            }
        }
        func modified(_ url: URL) -> Date { (try? fm.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast }
        return found.sorted { modified($0) > modified($1) }
    }
}
