import CryptoKit
import Foundation

/// Everything needed to build a native macOS port of Oracle of Ages or Oracle of Seasons from pinned sources.
public struct BuildRecipe: Equatable, Sendable {
    public struct Source: Codable, Equatable, Sendable {
        public var name: String
        public var repository: URL
        public var commit: String
        /// Subdirectory inside the build's `source/` folder, or "" for the root repo.
        public var path: String

        public init(name: String, repository: URL, commit: String, path: String) {
            self.name = name
            self.repository = repository
            self.commit = commit
            self.path = path
        }

        public var shortCommit: String { String(commit.prefix(7)) }
        public var commitURL: URL { repository.appending(path: "commit/\(commit)") }
    }

    public struct Tool: Codable, Equatable, Sendable {
        public var name: String
        public var version: String
        public var url: URL
        public var sha256: String
        public var executable: String

        public init(name: String, version: String, url: URL, sha256: String, executable: String) {
            self.name = name
            self.version = version
            self.url = url
            self.sha256 = sha256
            self.executable = executable
        }

        public var folderName: String { "\(name)-\(version)" }
    }

    public struct Library: Codable, Equatable, Sendable {
        public var source: Source
        public var options: [String]

        public init(source: Source, options: [String]) {
            self.source = source
            self.options = options
        }
    }

    public var game: Game
    public var version: String
    public var sources: [Source]
    public var cmake: Tool
    public var ninja: Tool
    public var libraries: [Library]
    public var notes: String

    public init(
        game: Game,
        version: String,
        sources: [Source],
        notes: String = "",
        cmake: Tool = BuildRecipe.cmake,
        ninja: Tool = BuildRecipe.ninja,
        libraries: [Library] = BuildRecipe.bundledLibraries
    ) {
        self.game = game
        self.version = version
        self.sources = sources
        self.notes = notes
        self.cmake = cmake
        self.ninja = ninja
        self.libraries = libraries
    }

    public var executable: String { game.executableName }
    public var folderName: String { "\(game.rawValue)-\(version)" }

    /// Stable key for the built libraries folder (`<tools>/libs-<key>/`).
    public var librariesKey: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(libraries)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined().prefix(12).description
    }

    public static let cmake = Tool(
        name: "cmake",
        version: "4.5.1",
        url: URL(string: "https://github.com/Kitware/CMake/releases/download/v4.5.1/cmake-4.5.1-macos-universal.tar.gz")!,
        sha256: "e1fb288543e4eb2a410e385ecebc64323bda51f0205782f2b094ccd5d572ca2d",
        executable: "cmake-4.5.1-macos-universal/CMake.app/Contents/bin/cmake"
    )

    public static let ninja = Tool(
        name: "ninja",
        version: "1.13.2",
        url: URL(string: "https://github.com/ninja-build/ninja/releases/download/v1.13.2/ninja-mac.zip")!,
        sha256: "c99048673aa765960a99cf10c6ddb9f1fad506099ff0a0e137ad8960a88f321b",
        executable: "ninja"
    )

    public static let bundledLibraries: [Library] = [
        Library(
            source: Source(
                name: "SDL2",
                repository: URL(string: "https://github.com/libsdl-org/SDL")!,
                commit: "5d249570393f7a37e037abf22cd6012a4cc56a71",
                path: "SDL2"
            ),
            options: ["-DSDL_SHARED=ON", "-DSDL_STATIC=OFF", "-DSDL_TEST=OFF", "-DCMAKE_INSTALL_NAME_DIR=@rpath"]
        ),
    ]

    public static let sharedSources: [Source] = [
        Source(
            name: "oracle-recompiled",
            repository: URL(string: "https://github.com/sp00nznet/oracle-recompiled")!,
            commit: "d1c1eab476a6c285c4e7f4d2d7af669ab584a7a2",
            path: ""
        ),
        Source(
            name: "gb-recompiled",
            repository: URL(string: "https://github.com/sp00nznet/gb-recompiled")!,
            commit: "1a11a309cdc9e01aa58447bdaf43b291efa346db",
            path: "gbrecomp"
        ),
        Source(
            name: "Dear ImGui",
            repository: URL(string: "https://github.com/ocornut/imgui")!,
            commit: "ba84d2d37253c89b17b2cb7b357e130093b79ef5",
            path: "gbrecomp/runtime/third_party/imgui"
        ),
    ]

    public static let currentVersion = "2026.12.04"

    public static let currentNotes = """
    - Tested macOS build of oracle-recompiled and gb-recompiled with bundled SDL2.
    - Keeps your saves and controller bindings when rebuilding.
    """

    public static let ages = BuildRecipe(game: .ages, version: currentVersion, sources: sharedSources, notes: currentNotes)
    public static let seasons = BuildRecipe(game: .seasons, version: currentVersion, sources: sharedSources, notes: currentNotes)

    /// Every pinned source across the recipe and its bundled libraries, for Settings › General › About.
    public static var allSources: [Source] {
        var seen = Set<String>()
        let all = sharedSources + bundledLibraries.map(\.source)
        return all.filter { seen.insert($0.name).inserted }
    }

    /// Generates a macOS-ready CMakeLists.txt for `<game.subdir>/` after `gbrecomp` writes its C files.
    /// Fixes `GBRT_DIR`, adds the runtime sources (`hwtrace.c`, `menu_gui.cpp`, `asset_viewer.cpp`),
    /// sets the game's window title, and configures `@executable_path` rpath for bundled SDL2.
    public func generatedCMakeLists() -> String {
        let prefix = game.executableName
        let title = game.windowTitle.replacingOccurrences(of: "\"", with: "\\\"")
        return """
        cmake_minimum_required(VERSION 3.16)
        project(\(prefix) C CXX)

        set(CMAKE_C_STANDARD 11)
        set(CMAKE_C_STANDARD_REQUIRED ON)
        set(CMAKE_CXX_STANDARD 17)
        set(CMAKE_CXX_STANDARD_REQUIRED ON)

        if(NOT CMAKE_BUILD_TYPE)
            set(CMAKE_BUILD_TYPE Release)
        endif()
        if(CMAKE_C_COMPILER_ID MATCHES "GNU|Clang|AppleClang")
            add_compile_options(-O2)
        endif()

        set(GBRT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../gbrecomp/runtime")
        find_package(SDL2 REQUIRED)

        add_library(gbrt STATIC
            ${GBRT_DIR}/src/gbrt.c
            ${GBRT_DIR}/src/ppu.c
            ${GBRT_DIR}/src/audio.c
            ${GBRT_DIR}/src/interpreter.c
            ${GBRT_DIR}/src/hwtrace.c
            ${GBRT_DIR}/src/platform_sdl.cpp
            ${GBRT_DIR}/src/menu_gui.cpp
            ${GBRT_DIR}/src/asset_viewer.cpp
        )

        target_sources(gbrt PRIVATE
            ${GBRT_DIR}/third_party/imgui/imgui.cpp
            ${GBRT_DIR}/third_party/imgui/imgui_draw.cpp
            ${GBRT_DIR}/third_party/imgui/imgui_tables.cpp
            ${GBRT_DIR}/third_party/imgui/imgui_widgets.cpp
            ${GBRT_DIR}/third_party/imgui/imgui_demo.cpp
            ${GBRT_DIR}/third_party/imgui/backends/imgui_impl_sdl2.cpp
            ${GBRT_DIR}/third_party/imgui/backends/imgui_impl_sdlrenderer2.cpp
        )
        target_include_directories(gbrt PUBLIC
            ${GBRT_DIR}/include
            ${GBRT_DIR}/third_party/imgui
            ${GBRT_DIR}/src
        )
        target_link_libraries(gbrt PUBLIC SDL2::SDL2)
        target_compile_definitions(gbrt PUBLIC
            GB_HAS_SDL2
            LA_HAS_IMGUI
            GBRT_WINDOW_TITLE="\(title)"
            GBRT_SAVE_NAME="\(prefix)"
        )

        add_executable(\(prefix)
            \(prefix)_main.c
            \(prefix).c
            \(prefix)_rom.c
        )
        set_target_properties(\(prefix) PROPERTIES
            BUILD_RPATH "@executable_path"
            INSTALL_RPATH "@executable_path"
        )
        target_link_libraries(\(prefix) gbrt)
        """
    }
}
