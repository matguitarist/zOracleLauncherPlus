import Foundation
import ProcessKit

/// Builds Oracle of Ages or Oracle of Seasons from the player's ROM on this Mac:
/// fetches pinned `oracle-recompiled` and `gb-recompiled`, compiles `gbrecomp`,
/// lifts the ROM into native C, compiles the native arm64 executable with bundled SDL2,
/// checks its dynamic links, and runs a headless smoke test.
public struct GameBuilder: Sendable {
    public enum Step: Int, CaseIterable, Sendable, Comparable {
        case sources, generate, compile, check

        public static func < (a: Step, b: Step) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Failure: Error, Equatable, Sendable {
        case missingTools([String])
        case damagedTool(String)
        case library(String, String)
        case linksOutside([String])
        case pathWithSpace(String)
        case fetch(String)
        case timedOut(String)
        case wrongCommit(String)
        case patch(String)
        case command(Step, String)
        case smokeTest(String)
    }

    public struct Toolchain: Equatable, Sendable {
        public var cmake: URL
        public var ninja: URL
        public var prefix: URL

        public init(cmake: URL, ninja: URL, prefix: URL) {
            self.cmake = cmake
            self.ninja = ninja
            self.prefix = prefix
        }

        public var sdl2Runtime: URL { prefix.appending(path: "lib/\(GameBuilder.sdl2Runtime)") }

        public static func hasCommandLineTools() -> Bool {
            guard let output = try? Shell.runSync("/usr/bin/xcrun", ["--find", "clang"], options: Shell.Options(timeout: .seconds(20))),
                  output.succeeded
            else { return false }
            return FileManager.default.isExecutableFile(atPath: output.text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    public static let sdl2Runtime = "libSDL2-2.0.0.dylib"

    public var recipe: BuildRecipe
    public var work: URL
    public var tools: Toolchain
    public var jobs: Int

    public init(recipe: BuildRecipe, work: URL, tools: Toolchain, jobs: Int = max(2, ProcessInfo.processInfo.activeProcessorCount - 2)) {
        self.recipe = recipe
        self.work = work
        self.tools = tools
        self.jobs = jobs
    }

    public var source: URL { work.appending(path: "source", directoryHint: .isDirectory) }
    public var recompilerSource: URL { source.appending(path: "gbrecomp", directoryHint: .isDirectory) }
    public var recompilerBuild: URL { work.appending(path: "recompiler", directoryHint: .isDirectory) }
    public var gameSource: URL { source.appending(path: recipe.game.subdir, directoryHint: .isDirectory) }
    public var gameBuild: URL { work.appending(path: "game", directoryHint: .isDirectory) }

    public struct Progress: Sendable {
        public var step: @Sendable (Step) -> Void
        public var compiled: @Sendable (Int, Int) -> Void
        public var line: @Sendable (String) -> Void

        public init(
            step: @escaping @Sendable (Step) -> Void = { _ in },
            compiled: @escaping @Sendable (Int, Int) -> Void = { _, _ in },
            line: @escaping @Sendable (String) -> Void = { _ in }
        ) {
            self.step = step
            self.compiled = compiled
            self.line = line
        }
    }

    public func build(rom: URL, cancel: Shell.CancelFlag? = nil, progress: Progress = Progress()) async throws -> URL {
        guard !work.path.contains(" ") else { throw Failure.pathWithSpace(work.path) }
        let fm = FileManager.default
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        let env = ["PATH": BuildTools.path(ninja: tools.ninja)]

        // 1. Fetch pinned repositories and patch c_emitter.cpp for --save-dir.
        progress.step(.sources)
        for src in recipe.sources {
            let destination = src.path.isEmpty ? source : source.appending(path: src.path, directoryHint: .isDirectory)
            try await Self.fetchRepository(src, into: destination, cancel: cancel, log: progress.line)
        }
        try applySaveDirPatch(log: progress.line)

        // 2. Build gbrecomp (recompiler) and lift the player's ROM to native C.
        progress.step(.generate)
        let gbrecomp = recompilerBuild.appending(path: "bin/gbrecomp")
        if !fm.isExecutableFile(atPath: gbrecomp.path) {
            progress.line("Configuring gbrecomp…")
            let cfg = try await Shell.run(
                tools.cmake.path,
                ["-S", recompilerSource.path, "-B", recompilerBuild.path] + BuildTools.commonCMake(ninja: tools.ninja),
                options: Shell.Options(directory: work, environment: env, stdout: .capture, stderr: .merged, timeout: .seconds(180), cancel: cancel, onLine: progress.line)
            )
            if cfg.cancelled { throw CancellationError() }
            guard cfg.succeeded else { throw Failure.command(.generate, cfg.text) }
            progress.line("Building gbrecomp…")
            let bld = try await Shell.run(
                tools.cmake.path,
                ["--build", recompilerBuild.path, "--target", "gbrecomp", "-j", "\(jobs)"],
                options: Shell.Options(directory: work, environment: env, stdout: .capture, stderr: .merged, timeout: .seconds(300), cancel: cancel, onLine: progress.line)
            )
            if bld.cancelled { throw CancellationError() }
            guard bld.succeeded, fm.isExecutableFile(atPath: gbrecomp.path) else {
                throw Failure.command(.generate, bld.text)
            }
        }
        try fm.createDirectory(at: gameSource, withIntermediateDirectories: true)
        // gbrecomp derives its output prefix from the ROM filename stem, so pass a temporary symlink
        // named `<executable>.gbc` (never copying the ROM) and remove it immediately after.
        let romLink = work.appending(path: "\(recipe.executable).gbc")
        try? fm.removeItem(at: romLink)
        try fm.createSymbolicLink(at: romLink, withDestinationURL: rom)
        defer { try? fm.removeItem(at: romLink) }
        progress.line("Recompiling \(recipe.game.name) from your ROM…")
        let gen = try await Shell.run(
            gbrecomp.path,
            Self.gbrecompArguments(romLink: romLink, outputDir: gameSource),
            options: Shell.Options(directory: source, environment: env, stdout: .capture, stderr: .merged, timeout: .seconds(300), cancel: cancel, onLine: progress.line)
        )
        if gen.cancelled { throw CancellationError() }
        guard gen.succeeded else { throw Failure.command(.generate, gen.text) }

        try recipe.generatedCMakeLists().write(to: gameSource.appending(path: "CMakeLists.txt"), atomically: true, encoding: .utf8)

        // 3. Compile the recompiled C code + gbrt runtime + ImGui with Ninja.
        progress.step(.compile)
        try? fm.removeItem(at: gameBuild)
        let cfgGame = try await Shell.run(
            tools.cmake.path,
            [
                "-S", gameSource.path,
                "-B", gameBuild.path,
            ] + BuildTools.commonCMake(ninja: tools.ninja) + [
                "-DCMAKE_PREFIX_PATH=\(tools.prefix.path)",
                "-DSDL2_DIR=\(tools.prefix.appending(path: "lib/cmake/SDL2").path)",
            ],
            options: Shell.Options(directory: work, environment: env, stdout: .capture, stderr: .merged, timeout: .seconds(180), cancel: cancel, onLine: progress.line)
        )
        if cfgGame.cancelled { throw CancellationError() }
        guard cfgGame.succeeded else { throw Failure.command(.compile, cfgGame.text) }

        let bldGame = try await Shell.run(
            tools.cmake.path,
            ["--build", gameBuild.path, "-j", "\(jobs)"],
            options: Shell.Options(directory: work, environment: env, stdout: .capture, stderr: .merged, timeout: .seconds(1200), cancel: cancel, onLine: { line in
                if let (done, total) = Self.parseNinjaProgress(line) {
                    progress.compiled(done, total)
                }
                progress.line(line)
            })
        )
        if bldGame.cancelled { throw CancellationError() }
        guard bldGame.succeeded else { throw Failure.command(.compile, bldGame.text) }

        let executable = gameBuild.appending(path: recipe.executable)
        guard fm.isExecutableFile(atPath: executable.path) else {
            throw Failure.command(.compile, "Executable \(recipe.executable) was not produced.")
        }

        let bundledSDL = gameBuild.appending(path: Self.sdl2Runtime)
        try? fm.removeItem(at: bundledSDL)
        try fm.copyItem(at: tools.sdl2Runtime, to: bundledSDL)

        // 4. Verify dynamic links and run a headless smoke test.
        progress.step(.check)
        try checkLinks(of: executable)
        try await smokeTest(executable: executable, cancel: cancel, log: progress.line)
        return gameBuild
    }

    public func cleanUp() {
        let fm = FileManager.default
        try? fm.removeItem(at: gameBuild)
        let prefix = recipe.executable
        for suffix in [".c", ".h", "_main.c", "_rom.c"] {
            try? fm.removeItem(at: gameSource.appending(path: "\(prefix)\(suffix)"))
        }
    }

    public func checkLinks(of binary: URL) throws {
        let output = try Shell.runSync("/usr/bin/otool", ["-L", binary.path], options: Shell.Options(timeout: .seconds(20)))
        guard output.succeeded else { throw Failure.command(.check, output.text) }
        let bad = Self.disallowedLinks(in: output.text)
        if !bad.isEmpty { throw Failure.linksOutside(bad) }
    }

    public static func disallowedLinks(in otoolOutput: String) -> [String] {
        var bad: [String] = []
        for line in otoolOutput.split(separator: "\n").dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let path = trimmed.split(separator: " ", maxSplits: 1).first.map(String.init) else { continue }
            if path.hasPrefix("/System/Library/") || path.hasPrefix("/usr/lib/")
                || path.hasPrefix("@rpath/") || path.hasPrefix("@executable_path/") || path.hasPrefix("@loader_path/") {
                continue
            }
            bad.append(path)
        }
        return bad
    }

    public static func gbrecompArguments(romLink: URL, outputDir: URL) -> [String] {
        [romLink.path, "-o", outputDir.path]
    }

    public static func parseNinjaProgress(_ line: String) -> (Int, Int)? {
        guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { return nil }
        let inside = line[line.index(after: line.startIndex)..<close]
        let parts = inside.split(separator: "/")
        guard parts.count == 2, let done = Int(parts[0]), let total = Int(parts[1]), total > 0 else { return nil }
        return (done, total)
    }

    private func smokeTest(executable: URL, cancel: Shell.CancelFlag?, log: @escaping @Sendable (String) -> Void) async throws {
        let tempSave = work.appending(path: "smoke-save", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: tempSave)
        try FileManager.default.createDirectory(at: tempSave, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempSave) }
        let output = try await Shell.run(
            executable.path,
            ["--save-dir", tempSave.path, "--limit", "500000"],
            options: Shell.Options(
                directory: executable.deletingLastPathComponent(),
                environment: ["SDL_VIDEODRIVER": "dummy", "SDL_AUDIODRIVER": "dummy"],
                stdout: .capture,
                stderr: .merged,
                timeout: .seconds(30),
                cancel: cancel,
                onLine: log
            )
        )
        if output.cancelled { throw CancellationError() }
        guard output.succeeded else {
            throw Failure.smokeTest(output.text)
        }
    }

    private func applySaveDirPatch(log: @escaping @Sendable (String) -> Void) throws {
        let file = recompilerSource.appending(path: "recompiler/src/codegen/c_emitter.cpp")
        guard var content = try? String(contentsOf: file, encoding: .utf8) else {
            throw Failure.patch("save-dir")
        }
        if content.contains("--save-dir") { return }
        let needle = "gb_platform_set_screenshot_prefix(argv[++i]);"
        guard let range = content.range(of: needle) else {
            throw Failure.patch("save-dir")
        }
        let addition = """
        gb_platform_set_screenshot_prefix(argv[++i]);\\n";
            main_ss << "        } else if (strcmp(argv[i], \\"--save-dir\\") == 0 && i + 1 < argc) {\\n";
            main_ss << "            gb_platform_set_save_dir(argv[++i]);
        """
        content.replaceSubrange(range, with: addition)
        try content.write(to: file, atomically: true, encoding: .utf8)
        log("Patched c_emitter.cpp for --save-dir support")
    }

    public static func fetchRepository(
        _ source: BuildRecipe.Source,
        into folder: URL,
        cancel: Shell.CancelFlag?,
        log: @escaping @Sendable (String) -> Void
    ) async throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: folder.appending(path: ".git").path) {
            let head = try? await Shell.run("/usr/bin/git", ["-C", folder.path, "rev-parse", "HEAD"], options: Shell.Options(timeout: .seconds(20), cancel: cancel))
            if head?.text.trimmingCharacters(in: .whitespacesAndNewlines) == source.commit {
                _ = try? await Shell.run("/usr/bin/git", ["-C", folder.path, "checkout", "--", "."], options: Shell.Options(timeout: .seconds(20), cancel: cancel))
                return
            }
        }
        try? fm.removeItem(at: folder)
        try fm.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        log("Fetching \(source.name) (\(source.shortCommit))…")
        let clone = try await Shell.run(
            "/usr/bin/git",
            ["clone", "--no-checkout", "--filter=blob:none", source.repository.absoluteString, folder.path],
            options: Shell.Options(stdout: .capture, stderr: .merged, timeout: .seconds(180), cancel: cancel, onLine: log)
        )
        if clone.cancelled { throw CancellationError() }
        guard clone.succeeded else { throw Failure.fetch(source.name) }
        let checkout = try await Shell.run(
            "/usr/bin/git",
            ["-C", folder.path, "checkout", "--force", source.commit],
            options: Shell.Options(stdout: .capture, stderr: .merged, timeout: .seconds(120), cancel: cancel, onLine: log)
        )
        if checkout.cancelled { throw CancellationError() }
        guard checkout.succeeded else { throw Failure.wrongCommit(source.name) }
    }
}
