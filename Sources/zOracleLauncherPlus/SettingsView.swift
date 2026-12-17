import AppKit
import AppShellUpdates
import ControllerKit
import SwiftUI
import zOracleLauncherPlusKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.settingsTab) {
            ForEach(SettingsTab.allCases) { tab in
                page(tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .noInitialFocus()
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        Form {
            switch tab {
            case .general: GeneralSettings()
            case .display: DisplaySettingsView()
            case .sound: SoundSettingsView()
            case .controls: ControlsSettingsView()
            case .appearance: AppearanceSettings()
            case .updates: UpdateSettings()
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: 520)
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, display, sound, controls, appearance, updates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .display: String(localized: "Display")
        case .sound: String(localized: "Sound")
        case .controls: String(localized: "Controls")
        case .appearance: String(localized: "Appearance")
        case .updates: String(localized: "Updates")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .display: "display"
        case .sound: "speaker.wave.2"
        case .controls: "gamecontroller"
        case .appearance: "paintpalette"
        case .updates: "arrow.triangle.2.circlepath"
        }
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section("Language") {
            Picker("Language", selection: $model.language) {
                Text("System (\(AppLanguage.systemName))").tag(AppLanguage.system)
                ForEach(AppLanguage.available, id: \.self) { language in
                    Text(verbatim: language.name).tag(language)
                }
            }
            if model.language != AppLanguage.atLaunch {
                HStack {
                    Text("The new language applies after a restart.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Restart Now") { AppLanguage.relaunch() }
                }
            }
        }
        GameArtSection()
        AchievementsSettingsSection()
        DataFolderSection()
        AboutSection()
    }
}

struct DataFolderSection: View {
    @Environment(AppModel.self) private var model
    @State private var choosing = false
    @State private var size: Int64?

    var body: some View {
        let folder = DataFolder.url
        Section {
            LabeledContent("Location") {
                Text(verbatim: folder.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .truncationMode(.middle)
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .help(folder.path(percentEncoded: false))
            }
            LabeledContent("Size") {
                Text(size.map { $0.formatted(.byteCount(style: .file).locale(.app)) } ?? String(localized: "Calculating…"))
            }
            if let move = model.dataMove {
                ProgressView(value: Double(move.done), total: Double(max(move.total, 1))) {
                    Text("Moving the data folder…")
                }
            }
            if DataFolder.isMissing {
                Label("The disk with the data folder isn't connected. Connect it, then reopen Oracle Launcher Plus.", systemImage: "externaldrive.badge.exclamationmark")
                    .symbolRenderingMode(.multicolor)
            }
            if let error = model.dataMoveError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
            HStack {
                Spacer()
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                    .help("Show the data folder in Finder")
                    .disabled(DataFolder.isMissing)
                Button("Move…") { choosing = true }
                    .help("Move profiles, saves and logs to another folder, such as an external drive")
                    .disabled(model.game != nil || model.install != nil || model.dataMove != nil || DataFolder.isMissing)
            }
        } header: {
            Text("Data Folder")
        } footer: {
            Text(footer)
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            guard case .success(let parent) = result else { return }
            Task {
                await model.moveDataFolder(into: parent)
                await measure()
            }
        }
        .task { await measure() }
    }

    private var footer: String {
        if model.game != nil { return String(localized: "Quit the game to move the data folder.") }
        if model.install != nil { return String(localized: "Wait for the build to finish to move the data folder.") }
        return String(localized: "Profiles with their saves, and logs. Moving copies them, checks the copy, then deletes the old folder.")
    }

    private func measure() async {
        size = await Task.detached(priority: .utility) { DataFolder.size() }.value
    }
}

struct AboutSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            LabeledContent("Oracle Launcher Plus", value: UpdateSettings.version)
            ForEach(Game.allCases) { game in
                LabeledContent(game.name) {
                    Text(model.newestProfile(of: game).map { String(localized: "Built \($0.gameVersion)") } ?? String(localized: "Not built yet"))
                }
            }
            LabeledContent("Made by") {
                Text(verbatim: "\(Credits.portAuthor), on gb-recompiled by \(Credits.upstreamRecompAuthor)")
            }
            LabeledContent("License") {
                Link(Credits.portLicenseName, destination: Credits.oracleRecompiledLicense)
            }
            HStack {
                Link("oracle-recompiled", destination: Credits.oracleRecompiled)
                Spacer()
                Link("gb-recompiled", destination: Credits.gbRecompiled)
            }
            Link("Controller icons: Universal Dynamic Input (CC0)", destination: ControllerIcons.creditURL)
            DisclosureGroup("Build sources") {
                ForEach(BuildRecipe.allSources, id: \.name) { source in
                    LabeledContent {
                        Link(source.shortCommit, destination: source.commitURL)
                            .monospaced()
                            .help(source.commit)
                    } label: {
                        Text(verbatim: source.name)
                    }
                }
            }
        } header: {
            Text("About")
        } footer: {
            Text("Oracle Launcher Plus ships no game files. It builds each game on this Mac from your own ROM, which stays where it is. Unofficial: not affiliated with Nintendo, Capcom or the ports' authors.")
        }
    }
}

enum AboutCredits {
    @MainActor static func credits(versions: [Game: String]) -> [AboutPanel.Credit] {
        let built = Game.allCases.map { game in
            versions[game].map { String(localized: "\(game.name) built from recipe \($0)") } ?? String(localized: "\(game.name) not built yet")
        }.joined(separator: "\n")
        return [
            .text(built + "\n" + String(localized: "The ports are by \(Credits.portAuthor), built on gb-recompiled by \(Credits.upstreamRecompAuthor).")),
            .links([
                ("oracle-recompiled", Credits.oracleRecompiled),
                (ControllerIcons.creditName, ControllerIcons.creditURL),
                ("MIT", Credits.oracleRecompiledLicense),
                ("gb-recompiled", Credits.gbRecompiled),
                ("MIT", Credits.gbRecompiledLicense),
            ]),
            .text(String(localized: "Oracle Launcher Plus ships no game files. Your ROMs stay where they are.")),
        ]
    }

    @MainActor static func make(versions: [Game: String]) -> NSAttributedString { AboutPanel.text(credits(versions: versions)) }

    @MainActor static func show(versions: [Game: String]) { AboutPanel.show(credits(versions: versions)) }
}

struct UpdateSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section("Automatic Updates") {
            Toggle(isOn: $model.checksForUpdates) {
                Text("Check for updates automatically")
                Text(updatesNote)
            }
            .disabled(!AppUpdater.shared.isAvailable)
            LabeledContent("Version \(Self.version)") {
                Button("Check Now") { AppUpdater.shared.checkForUpdates() }
                    .disabled(!AppUpdater.shared.isAvailable)
            }
        }
        Section("Game Source (oracle-recompiled)") {
            Toggle(isOn: $model.offersTestBuilds) {
                Text("Offer test builds (latest upstream)")
                Text("Allows rebuilding directly from the latest commit on GitHub. Untested; your current build and saves stay safe if a build fails.")
            }
            LabeledContent("Tested recipe \(BuildRecipe.currentVersion)") {
                Button("Check Now") { Task { await model.checkForUpstreamUpdate(force: true) } }
                    .disabled(model.checkingUpstream || model.install != nil)
            }
        }
    }

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }

    private var updatesNote: String {
        guard AppUpdater.shared.isAvailable else { return String(localized: "Updates are off in this build.") }
        guard let last = AppUpdater.shared.lastCheck else { return String(localized: "Looks once a day for a new version on GitHub.") }
        return String(localized: "Looks once a day for a new version on GitHub. Last checked \(last.formatted(.relative(presentation: .named))).")
    }
}
