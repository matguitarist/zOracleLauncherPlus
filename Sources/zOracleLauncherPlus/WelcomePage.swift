import SwiftUI
import UniformTypeIdentifiers
import zOracleLauncherPlusKit

struct WelcomePage: View {
    @Environment(AppModel.self) private var model
    @State private var dropTargeted = false

    static let romTypes: [UTType] = [UTType(filenameExtension: "gbc"), UTType(filenameExtension: "gb"), .zip, UTType(filenameExtension: "7z")].compactMap { $0 }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: Space.xxl) {
            VStack(spacing: Space.sm) {
                Text("Play \(model.activeGame.name) on This Mac")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                Text("Oracle Launcher Plus builds \(model.activeGame.port), a native port of \(model.activeGame.name), on this Mac from your own ROM.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
            dropZone
            footer
            if model.forceWelcome, model.currentProfile != nil {
                Button("Back to Play") { model.forceWelcome = false }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fileImporter(isPresented: $model.showChooser, allowedContentTypes: Self.romTypes) { result in
            if case .success(let url) = result { Task { await model.choose(url) } }
        }
        .onChange(of: model.welcome) {
            AccessibilityNotification.Announcement(title).post()
        }
    }

    private var dropZone: some View {
        Button { if !isChecking { model.showChooser = true } } label: {
            VStack(spacing: Space.md) {
                Group {
                    if isChecking {
                        ProgressView().controlSize(.large)
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: 40))
                            .foregroundStyle(symbolStyle)
                    }
                }
                .frame(height: 48)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(model.rom?.path ?? detail)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("drop-content", area: "drop-zone")
            .padding(Space.xxl)
            .frame(width: 440, height: 216)
            .cardBackground(highlighted: dropTargeted)
            .gridArea("drop-zone", inset: Space.xxl)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(dropTargeted ? Palette.accent : borderColor, style: StrokeStyle(lineWidth: 2, dash: [8, 4]))
            }
            .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Choose your ROM")
        .accessibilityValue(title)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, !isChecking else { return false }
            Task { await model.choose(url) }
            return true
        } isTargeted: { dropTargeted = $0 }
    }

    @ViewBuilder private var footer: some View {
        switch model.welcome {
        case .ready:
            VStack(spacing: Space.sm) {
                Button("Build Game") { model.startInstall() }
                    .disabled(model.install != nil)
                    .help(model.install != nil ? String(localized: "Wait for the other game to finish building.") : "")
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                Button("Choose Another…") { model.showChooser = true }
                    .buttonStyle(.borderless)
            }
        case .failed:
            Button("Choose Another…") { model.showChooser = true }
                .controlSize(.large)
        case .empty, .checking:
            VStack(spacing: Space.md) {
                Button("Choose…") { model.showChooser = true }
                    .controlSize(.large)
                    .disabled(isChecking)
                Text("Your ROM stays where it is and nothing is uploaded. It's only read on this Mac to build the native port.")
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var isChecking: Bool { model.isCheckingROM }

    private enum Verdict { case match, wrongCopy, notOracle }

    private var verdict: Verdict? {
        switch model.welcome {
        case .ready: .match
        case .failed(let problem, _): problem.game != nil ? .wrongCopy : .notOracle
        case .empty, .checking: nil
        }
    }

    private var symbol: String {
        switch verdict {
        case .match: "checkmark.circle.fill"
        case .wrongCopy: "exclamationmark.triangle.fill"
        case .notOracle: "xmark.octagon.fill"
        case nil: "arrow.down.doc"
        }
    }

    private var verdictColor: Color? {
        switch verdict {
        case .match: .green
        case .wrongCopy: .yellow
        case .notOracle: .red
        case nil: nil
        }
    }

    private var symbolStyle: AnyShapeStyle {
        verdictColor.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary)
    }

    private var borderColor: Color {
        verdictColor?.opacity(0.7) ?? Color.secondary.opacity(0.4)
    }

    private var title: String {
        switch model.welcome {
        case .empty: String(localized: "Drop your ROM here, or choose it.")
        case .checking: String(localized: "Checking your ROM…")
        case .failed(let problem, _): problem.message
        case .ready: String(localized: "\(model.activeGame.romName) found")
        }
    }

    private var detail: String? {
        switch model.welcome {
        case .empty: String(localized: ".gbc, or a .zip or .7z holding one")
        case .checking(let name), .failed(_, let name): name
        case .ready: model.rom?.name
        }
    }
}
