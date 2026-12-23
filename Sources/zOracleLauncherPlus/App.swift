import AchievementsKitUI
import AppKit
import AppShellUpdates
import AppTestKit
import ControllerKit
import FileKit
import LogKit
import LogKitUI
import ProcessKit
import SwiftData
import SwiftUI
import zOracleLauncherPlusKit

// zOracleLauncherPlus (Oracle Launcher Plus)
//   zOracleLauncherPlus                      the app
//   APP_STORE=<file> zOracleLauncherPlus     use the database <file> (in /tmp) instead of the real one
//   APP_SNAPSHOT=<dir> zOracleLauncherPlus   save PNGs of every page and Settings tab in light and dark mode, then quit
//   APP_SEED=1 zOracleLauncherPlus           with APP_STORE: sample profiles and log lines for snapshots
//   zOracleLauncherPlus --selftest           run the self-test on a /tmp store and quit with 0 or 1
//   APP_ACCENT=<id> zOracleLauncherPlus      run with another accent from Theme.all (UI/Theme.swift)
//   APP_GRID=1 zOracleLauncherPlus           draw the 8 pt grid and layout probes over the window

@main
struct zOracleLauncherPlusApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel(container: Store.makeContainer())

    init() {
        ThemeStore.configure(brand: AccentOption(id: "brand", name: "Oracle Emerald", shades: .init(light: 0x6EE7A8, base: 0x16A34A, deep: 0x15803D)))
    }

    var body: some Scene {
        Window("Oracle Launcher Plus", id: "main") {
            ContentView()
                .environment(model)
                .whatsNew(app: "Oracle Launcher Plus", repository: "matguitarist/zOracleLauncherPlus")
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
                .frame(minWidth: 820, minHeight: 520)
                .modelContainer(model.container)
        }
        .defaultSize(width: 1000, height: 680)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
            ToolbarCommands()
            CommandGroup(replacing: .newItem) {
                Button("Choose ROM…") { model.sidebar = SidebarItem(model.activeGame); model.forceWelcome = true; model.showChooser = true }
                    .keyboardShortcut("o")
                    .disabled(model.isCheckingROM)
            }
            CommandMenu("Game") {
                Button("Play") { model.sidebar = SidebarItem(model.activeGame); Task { await model.play() } }
                    .keyboardShortcut("r")
                    .disabled(model.isPlaying || model.install != nil || model.currentProfile == nil)
                Button("Stop") { model.sidebar = SidebarItem(model.activeGame); model.confirmStop = true }
                    .keyboardShortcut(".")
                    .disabled(!model.isPlaying)
            }
            CommandMenu("Profile") {
                let profile = model.currentProfile
                let off = profile == nil || model.renameTarget != nil || model.deleteTarget != nil
                Button("Rename…") { model.renameTarget = profile }
                    .disabled(off)
                Button("Duplicate") { if let profile { model.startDuplicate(profile) } }
                    .keyboardShortcut("d")
                    .disabled(off || model.duplicating || profile.map(model.isBusy) == true)
                Button("Show in Finder") { if let profile { model.reveal(profile) } }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                    .disabled(off)
                Divider()
                Button("Back Up Saves") { if let profile { model.startBackup(profile) } }
                    .keyboardShortcut("b")
                    .disabled(off || model.backingUp || model.backupsFor != nil)
                Button("Saves…") { model.backupsFor = profile }
                    .keyboardShortcut("b", modifiers: [.command, .shift])
                    .disabled(off || model.backupsFor != nil)
                Divider()
                Button("Delete…") { model.deleteTarget = profile }
                    .keyboardShortcut(.delete)
                    .disabled(off || profile.map(model.isBusy) == true)
            }
            PageCommands(pages: SidebarItem.allCases, title: \.title) { model.sidebar = $0 }
            StandardCommands(
                app: "Oracle Launcher Plus",
                repository: "matguitarist/zOracleLauncherPlus",
                updates: AppUpdates(isAvailable: AppUpdater.shared.isAvailable) { AppUpdater.shared.checkForUpdates() },
                about: { AboutCredits.show(versions: model.newestVersions) },
                log: .page { model.sidebar = .log },
                logShortcut: KeyboardShortcut("l", modifiers: [.command, .option])
            ) {
                Button("oracle-recompiled on GitHub") {
                    NSWorkspace.shared.open(Credits.oracleRecompiled)
                }
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .themed()
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        _ = AppUpdater.shared
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@Observable
final class AppModel {
    var sidebar: SidebarItem? = .ages {
        didSet { if let game = sidebar?.game { activeGame = game } }
    }
    var activeGame: Game = .ages
    var gameArt: [Game: GameArt] = [:]
    let achievements = AchievementsLibrary<Game>.oracle()
    var showsArt = Store.isOverridden || UserDefaults.standard.object(forKey: AppModel.showsArtKey) as? Bool ?? true {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(showsArt, forKey: AppModel.showsArtKey) }
            refreshArt()
        }
    }
    var artFolder: URL? = Store.isOverridden ? nil : UserDefaults.standard.string(forKey: AppModel.artFolderKey).map { URL(fileURLWithPath: $0, isDirectory: true) } {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(artFolder?.path, forKey: AppModel.artFolderKey) }
            refreshArt()
        }
    }
    var settingsTab: SettingsTab = .general
    /// The connected controllers, for Settings › Controls and for the buttons a game starts with.
    let controllers = ControllerMonitor.forApp(defaults: Store.isOverridden ? nil : .standard)
    var language = AppLanguage.current {
        didSet { language.apply() }
    }
    var checksForUpdates = AppUpdater.shared.automaticallyChecks {
        didSet { AppUpdater.shared.automaticallyChecks = checksForUpdates }
    }
    var offersTestBuilds = Store.isOverridden ? false : UserDefaults.standard.bool(forKey: AppModel.offersTestBuildsKey) {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(offersTestBuilds, forKey: AppModel.offersTestBuildsKey) }
        }
    }
    var upstreamState: BranchUpdateState? = Store.isOverridden ? nil : UpdateSchedule.readCache(BranchUpdateState.self, from: DataFolder.upstreamCache)
    var checkingUpstream = false
    var upstreamCheckError: String?

    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let log = Store.log
    let logViewer: LogViewerModel

    var welcomeStates: [Game: WelcomeState] = [:]
    var welcome: WelcomeState {
        get { welcomeStates[activeGame] ?? .empty }
        set { welcomeStates[activeGame] = newValue }
    }
    var showChooser = false
    var selection: UUID?
    var forceWelcome = false

    var profiles: [Profile] {
        (try? context.fetch(FetchDescriptor<Profile>(sortBy: [SortDescriptor(\.installedAt, order: .reverse)]))) ?? []
    }

    func newestProfile(of game: Game) -> Profile? { profiles.first { $0.game == game } }

    var newestVersions: [Game: String] {
        Dictionary(uniqueKeysWithValues: Game.allCases.compactMap { game in newestProfile(of: game).map { (game, $0.gameVersion) } })
    }

    var currentProfile: Profile? {
        let mine = profiles.filter { $0.game == activeGame }
        return mine.first { $0.uuid == selection } ?? mine.first
    }

    var game: GameRunner? { didSet { playStartedAt = game?.startedAt } }
    var playStartedAt: Date?
    var startingGame = false
    var playFailure: GameRunner.StartError?
    var confirmStop = false
    var lastGameFailure: GameFailure?
    var logSheet: LogSheetItem?
    var reportError: String?

    var install: InstallState?
    var installTask: Task<Void, Never>?
    var buildCancel: Shell.CancelFlag?

    var dataMove: (done: Int64, total: Int64)?
    var dataMoveError: String?
    var dataFolderMoves = 0

    var renameTarget: Profile?
    var deleteTarget: Profile?
    var duplicating = false
    var profileMessage: ProfileMessage?
    var backupsFor: Profile?
    var backingUp = false
    var backupMessage: String?
    var backupError: String?

    var isCheckingROM: Bool {
        if case .checking = welcome { return true }
        return false
    }

    init(container: ModelContainer) {
        self.container = container
        logViewer = LogViewerModel(store: Store.log)
        for game in Game.allCases where rom(for: game) != nil { welcomeStates[game] = .ready }
        if !Store.isOverridden {
            Task { await checkForUpstreamUpdate() }
        }
    }

    var rom: RomSource? { rom(for: activeGame) }

    func rom(for game: Game) -> RomSource? {
        ((try? context.fetch(FetchDescriptor<RomSource>())) ?? []).first { $0.game == game }
    }

    func choose(_ url: URL) async {
        welcome = .checking(url.lastPathComponent)
        let result = await Task.detached(priority: .userInitiated) { () async -> Result<ROMCheck.ROM, ROMCheck.Problem> in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do throws(ROMCheck.Problem) { return .success(try await ROMCheck.check(url, games: Game.allCases)) } catch { return .failure(error) }
        }.value
        switch result {
        case .success(let found):
            log.post(.info, "ROM accepted: \(found.url.path)\(found.member.isEmpty ? "" : " (\(found.member))")", source: "ROM")
            for old in (try? context.fetch(FetchDescriptor<RomSource>())) ?? [] where old.game == found.game { context.delete(old) }
            context.insert(RomSource(rom: found))
            try? context.save()
            if found.game != activeGame {
                welcomeStates[activeGame] = rom == nil ? .empty : .ready
                sidebar = SidebarItem(found.game)
            }
            welcomeStates[found.game] = .ready
            refreshArt()
        case .failure(let problem):
            log.post(.warning, "ROM refused: \(url.path): \(problem)", source: "ROM")
            welcome = .failed(problem, url.lastPathComponent)
        }
    }

    func moveDataFolder(into parent: URL) async {
        guard game == nil, install == nil, dataMove == nil else { return }
        dataMoveError = nil
        dataMove = (0, 0)
        let source = DataFolder.url
        let keeping = DataFolder.keeping(for: source)
        let result = await Task.detached(priority: .userInitiated) { () -> Result<URL, FolderMove.Failure> in
            let scoped = parent.startAccessingSecurityScopedResource()
            defer { if scoped { parent.stopAccessingSecurityScopedResource() } }
            return Result { () throws(FolderMove.Failure) in
                try FolderMove.move(source, into: parent, keeping: keeping) { done, total in
                    Task { @MainActor in self.dataMove = (done, total) }
                }
            }
        }.value
        switch result {
        case .success(let moved):
            log.post(.info, "Moved the data folder from \(source.path) to \(moved.path)", source: "Data")
            DataFolder.setLocation(moved)
            dataFolderMoves += 1
        case .failure(let failure):
            log.post(.error, "Unable to move the data folder to \(parent.path): \(failure)", source: "Data")
            dataMoveError = failure.message
        }
        dataMove = nil
    }

    func load() {
        let profiles = (try? context.fetchCount(FetchDescriptor<Profile>())) ?? 0
        log.post(.info, "Opened the database (\(profiles) profiles)", source: "App")
        GameLaunch.removeLeftoverROMs(in: DataFolder.runROM)
        refreshArt()
        if DataFolder.isMissing { log.post(.warning, "The data folder's disk isn't connected: \(DataFolder.url.path)", source: "Data") }
    }
}

nonisolated enum Store {
    static var isOverridden: Bool { TestRun.isTestRun() }

    static var url: URL {
        if let test = TestRun.store() { return test }
        let dir = URL.applicationSupportDirectory.appending(path: "zOracleLauncherPlus", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "zOracleLauncherPlus.store")
    }

    static func makeContainer() -> ModelContainer {
        do {
            return try ModelContainer(for: Profile.self, RomSource.self, configurations: ModelConfiguration(url: url))
        } catch {
            fatalError("Could not open the database at \(url.path): \(error)")
        }
    }

    static var logURL: URL {
        isOverridden ? url.deletingPathExtension().appendingPathExtension("log") : LogStore.defaultFileURL(app: "zOracleLauncherPlus")
    }

    @MainActor static let log = LogStore(fileURL: logURL)
}
