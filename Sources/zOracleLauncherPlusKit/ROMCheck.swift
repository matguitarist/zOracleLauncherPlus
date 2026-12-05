import ArchiveKit
import CryptoKit
import Foundation

/// Checks a `.gbc`, `.zip`, or `.7z` file against the supported Oracle of Ages and Oracle of Seasons ROMs.
/// Reads in place; archives are read in memory and never unpacked permanently.
public enum ROMCheck {
    public enum Kind: String, Codable, Equatable, Sendable {
        case file, zip, sevenZip = "7z"
    }

    public struct ROM: Equatable, Sendable {
        public var url: URL
        public var game: Game
        public var kind: Kind
        public var member: String
        public var sha1: String

        public init(url: URL, game: Game, kind: Kind, member: String, sha1: String) {
            self.url = url
            self.game = game
            self.kind = kind
            self.member = member
            self.sha1 = sha1
        }
    }

    public enum Problem: Error, Equatable, Sendable {
        case notROM
        case unreadable
        case archiveWithoutROM
        case archiveWithSeveralROMs
        case wrongSize
        case otherGame(String)
        case otherVersion(Game)
        case patched(Game)

        public var game: Game? {
            switch self {
            case .otherVersion(let g), .patched(let g): g
            default: nil
            }
        }
    }

    static let maxBytes = 8 * 1024 * 1024

    public static func check(_ url: URL, games: [Game] = Game.allCases) async throws(Problem) -> ROM {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "gbc", "gb":
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { throw .unreadable }
            let (game, sha1) = try verify(data: data, games: games)
            return ROM(url: url, game: game, kind: .file, member: "", sha1: sha1)
        case "zip":
            let (member, data) = try await readArchive(url, kind: .zip)
            let (game, sha1) = try verify(data: data, games: games)
            return ROM(url: url, game: game, kind: .zip, member: member, sha1: sha1)
        case "7z":
            let (member, data) = try await readArchive(url, kind: .sevenZip)
            let (game, sha1) = try verify(data: data, games: games)
            return ROM(url: url, game: game, kind: .sevenZip, member: member, sha1: sha1)
        default:
            throw .notROM
        }
    }

    public static func verify(data: Data, games: [Game] = Game.allCases) throws(Problem) -> (Game, String) {
        let sizes = Set(games.map(\.size))
        guard sizes.contains(data.count) else { throw .wrongSize }
        let sha1 = Self.sha1(of: data)
        if let exact = games.first(where: { $0.sha1 == sha1 }) {
            return (exact, sha1)
        }
        let title = readHeaderTitle(from: data)
        if let game = games.first(where: { title.hasPrefix($0.headerTitle) }) {
            if headerChecksumValid(data) {
                throw .otherVersion(game)
            } else {
                throw .patched(game)
            }
        }
        if !title.isEmpty {
            throw .otherGame(title)
        }
        throw .notROM
    }

    public static func readHeaderTitle(from data: Data) -> String {
        guard data.count > 0x0143 else { return "" }
        let slice = data[0x0134..<0x013F]
        var bytes: [UInt8] = []
        for b in slice {
            if b == 0 { break }
            if b >= 32 && b <= 126 { bytes.append(b) }
        }
        return String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
    }

    public static func headerChecksumValid(_ data: Data) -> Bool {
        guard data.count > 0x014D else { return false }
        var sum: UInt8 = 0
        for i in 0x0134...0x014C {
            sum = sum &- data[i] &- 1
        }
        return sum == data[0x014D]
    }

    public static func sha1(of data: Data) -> String {
        Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func readMember(_ member: String, in url: URL, kind: Kind) async throws -> Data {
        switch kind {
        case .file: try Data(contentsOf: url)
        case .zip: try await Zip.read(member, from: url, limit: maxBytes)
        case .sevenZip: try await AnyArchive.read(member, from: url, limit: maxBytes)
        }
    }

    private static func readArchive(_ url: URL, kind: Kind) async throws(Problem) -> (String, Data) {
        let entries: [String]
        do {
            entries = kind == .zip ? try Zip.names(url) : try await AnyArchive.names(url)
        } catch {
            throw .unreadable
        }
        let roms = entries.filter {
            let lower = ($0 as NSString).pathExtension.lowercased()
            return (lower == "gbc" || lower == "gb") && !$0.hasPrefix("__MACOSX/")
        }
        if roms.isEmpty { throw .archiveWithoutROM }
        if roms.count > 1 { throw .archiveWithSeveralROMs }
        let entry = roms[0]
        do {
            let data = try await readMember(entry, in: url, kind: kind)
            return (entry, data)
        } catch ArchiveError.tooLarge {
            throw .wrongSize
        } catch {
            throw .unreadable
        }
    }
}
