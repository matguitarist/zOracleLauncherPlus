import DownloadKit
import Foundation
import ProcessKit

/// Downloads pinned CMake and Ninja (SHA-256 verified) and builds SDL2 from source into `<buildRoot>/Tools/`,
/// so building needs only Apple's Command Line Tools and never Homebrew.
public enum BuildTools {
    public enum ToolState: Equatable, Sendable {
        case missing, ready, mismatch
    }

    public static let deploymentTarget = "14.0"

    public static func root(caches: URL, temporary: URL) -> URL {
        caches.path.contains(" ") ? temporary : caches
    }

    public static func commonCMake(ninja: URL) -> [String] {
        [
            "-G", "Ninja",
            "-DCMAKE_BUILD_TYPE=Release",
            "-DCMAKE_MAKE_PROGRAM=\(ninja.path)",
            "-DCMAKE_OSX_ARCHITECTURES=arm64",
            "-DCMAKE_OSX_DEPLOYMENT_TARGET=\(deploymentTarget)",
            "-DCMAKE_IGNORE_PREFIX_PATH=/opt/homebrew;/usr/local",
        ]
    }

    public static func path(ninja: URL) -> String {
        "\(ninja.deletingLastPathComponent().path):/usr/bin:/bin:/usr/sbin:/sbin"
    }

    public static func prepare(
        recipe: BuildRecipe,
        folder: URL,
        cancel: Shell.CancelFlag? = nil,
        log: @escaping @Sendable (String) -> Void = { _ in }
    ) async throws -> GameBuilder.Toolchain {
        guard GameBuilder.Toolchain.hasCommandLineTools() else {
            throw GameBuilder.Failure.missingTools(["Command Line Tools"])
        }
        guard !folder.path.contains(" ") else {
            throw GameBuilder.Failure.pathWithSpace(folder.path)
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let cmake = try await prepareTool(recipe.cmake, in: folder, cancel: cancel, log: log)
        let ninja = try await prepareTool(recipe.ninja, in: folder, cancel: cancel, log: log)
        let prefix = try await prepareLibraries(recipe, cmake: cmake, ninja: ninja, in: folder, cancel: cancel, log: log)
        return GameBuilder.Toolchain(cmake: cmake, ninja: ninja, prefix: prefix)
    }

    public static func toolState(_ tool: BuildRecipe.Tool, in folder: URL) -> ToolState {
        let fm = FileManager.default
        let home = folder.appending(path: tool.folderName, directoryHint: .isDirectory)
        let stamp = home.appending(path: ".sha256")
        let executable = home.appending(path: tool.executable)
        guard fm.fileExists(atPath: home.path) else { return .missing }
        guard fm.isExecutableFile(atPath: executable.path),
              let saved = try? String(contentsOf: stamp, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
              saved.lowercased() == tool.sha256.lowercased()
        else { return .mismatch }
        return .ready
    }

    private static func prepareTool(
        _ tool: BuildRecipe.Tool,
        in folder: URL,
        cancel: Shell.CancelFlag?,
        log: @escaping @Sendable (String) -> Void
    ) async throws -> URL {
        let fm = FileManager.default
        let home = folder.appending(path: tool.folderName, directoryHint: .isDirectory)
        let executable = home.appending(path: tool.executable)
        switch toolState(tool, in: folder) {
        case .ready:
            return executable
        case .mismatch:
            log("\(tool.folderName) in Tools isn't the one the recipe names; downloading it again")
            try? fm.removeItem(at: home)
        case .missing:
            try? fm.removeItem(at: home)
        }
        log("Downloading \(tool.folderName)…")
        let archive = folder.appending(path: "downloads/\(tool.url.lastPathComponent)")
        defer { try? fm.removeItem(at: archive) }
        do {
            try await Download.file(
                tool.url,
                to: archive,
                sha256: tool.sha256,
                options: DownloadOptions(userAgent: "zOracleLauncherPlus", retry: .standard)
            )
        } catch DownloadError.checksumMismatch {
            throw GameBuilder.Failure.damagedTool(tool.folderName)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .timedOut {
            throw GameBuilder.Failure.timedOut(tool.folderName)
        } catch {
            throw GameBuilder.Failure.fetch("\(tool.folderName): \(error)")
        }
        if cancel?.isCancelled == true { throw CancellationError() }
        let staging = folder.appending(path: "\(tool.folderName).partial", directoryHint: .isDirectory)
        try? fm.removeItem(at: staging)
        defer { try? fm.removeItem(at: staging) }
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        // macOS bsdtar unpacks both .tar.gz and .zip archives.
        let unpacked = try await Shell.run(
            "/usr/bin/tar",
            ["-xf", archive.path, "-C", staging.path],
            options: Shell.Options(stderr: .merged, timeout: .seconds(300), cancel: cancel)
        )
        let unpackedExec = staging.appending(path: tool.executable)
        guard unpacked.succeeded, fm.isExecutableFile(atPath: unpackedExec.path) else {
            throw GameBuilder.Failure.damagedTool(tool.folderName)
        }
        try tool.sha256.write(to: staging.appending(path: ".sha256"), atomically: true, encoding: .utf8)
        try? fm.removeItem(at: home)
        try fm.moveItem(at: staging, to: home)
        return executable
    }

    private static func prepareLibraries(
        _ recipe: BuildRecipe,
        cmake: URL,
        ninja: URL,
        in folder: URL,
        cancel: Shell.CancelFlag?,
        log: @escaping @Sendable (String) -> Void
    ) async throws -> URL {
        let fm = FileManager.default
        let prefix = folder.appending(path: "libs-\(recipe.librariesKey)", directoryHint: .isDirectory)
        let marker = prefix.appending(path: ".ready")
        let sdlRuntime = prefix.appending(path: "lib/\(GameBuilder.sdl2Runtime)")
        if fm.fileExists(atPath: marker.path), fm.fileExists(atPath: sdlRuntime.path) {
            return prefix
        }
        try? fm.removeItem(at: prefix)
        try fm.createDirectory(at: prefix, withIntermediateDirectories: true)
        let srcRoot = folder.appending(path: "src", directoryHint: .isDirectory)
        try fm.createDirectory(at: srcRoot, withIntermediateDirectories: true)
        let env = ["PATH": path(ninja: ninja)]

        for library in recipe.libraries {
            let src = srcRoot.appending(path: library.source.path, directoryHint: .isDirectory)
            try await GameBuilder.fetchRepository(library.source, into: src, cancel: cancel, log: log)
            let buildDir = srcRoot.appending(path: "\(library.source.path)-build", directoryHint: .isDirectory)
            try? fm.removeItem(at: buildDir)
            log("Configuring \(library.source.name)…")
            let configure = try await Shell.run(
                cmake.path,
                ["-S", src.path, "-B", buildDir.path] + commonCMake(ninja: ninja) + ["-DCMAKE_INSTALL_PREFIX=\(prefix.path)"] + library.options,
                options: Shell.Options(directory: folder, environment: env, stdout: .capture, stderr: .merged, timeout: .seconds(300), cancel: cancel, onLine: log)
            )
            if configure.cancelled { throw CancellationError() }
            guard configure.succeeded else {
                throw GameBuilder.Failure.library(library.source.name, configure.text)
            }
            log("Building \(library.source.name)…")
            let build = try await Shell.run(
                cmake.path,
                ["--build", buildDir.path, "--target", "install"],
                options: Shell.Options(directory: folder, environment: env, stdout: .capture, stderr: .merged, timeout: .seconds(600), cancel: cancel, onLine: log)
            )
            if build.cancelled { throw CancellationError() }
            guard build.succeeded else {
                throw GameBuilder.Failure.library(library.source.name, build.text)
            }
            try? fm.removeItem(at: buildDir)
        }
        try recipe.librariesKey.write(to: marker, atomically: true, encoding: .utf8)
        return prefix
    }
}
