import Arc7zDomain
import Arc7zApplication
import Arc7zLocalization
import SwiftUI

package struct ArchiveSettingsView: View {
    @ObservedObject var model: BrowserModel
    @State private var draft = ArchiveSettings()
    @State private var command = SevenZipCommand.add
    @State private var saveError: String?

    package init(model: BrowserModel) { self.model = model }

    private var executable: URL? { model.executable(for: draft) }
    private var customExecutable: String { draft.executablePath.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var validationError: String? {
        if !customExecutable.isEmpty && executable == nil {
            return L10n.text("settings.enterTheAbsolutePathToTheZipExecutable")
        }
        if !(0...256).contains(draft.threadCount) {
            return L10n.text("settings.enterAThreadCountFromTo")
        }
        do {
            for command in SevenZipCommand.allCases { _ = try model.commandOptions(command, settings: draft) }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private var commandOptions: Binding<String> {
        Binding(get: { draft.commandOptions[command.rawValue] ?? "" }, set: {
            draft.setOptions($0, for: command)
        })
    }

    package var body: some View {
        VStack(spacing: 0) {
            TabView {
                general.tabItem { Label(L10n.text("settings.general"), systemImage: "gearshape") }
                commands.tabItem { Label(L10n.text("settings.commands"), systemImage: "terminal") }
                system.tabItem { Label(L10n.text("settings.system"), systemImage: "desktopcomputer") }
            }
            .padding(.top, 12)
            .frame(height: 465)
            if let error = validationError ?? saveError {
                Label(error, systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Button(L10n.text("settings.restoreDefaults")) { draft = ArchiveSettings() }
                Spacer()
                Button(L10n.text("settings.discardChanges")) { draft = model.settings }
                    .disabled(draft == model.settings)
                Button(L10n.text("settings.save")) {
                    do { try model.saveSettings(draft) }
                    catch { saveError = error.localizedDescription }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(draft == model.settings || validationError != nil)
            }
            .padding(16)
        }
        .frame(width: 610)
        .tint(Palette.accent)
        .onAppear { draft = model.settings }
        .onChange(of: draft) { _, _ in saveError = nil }
    }

    private var system: some View {
        Form {
            Section(L10n.text("settings.language")) {
                Text(L10n.text("settings.languageHint"))
                    .foregroundStyle(.secondary)
            }
            Section(L10n.text("settings.editor")) {
                TextField(L10n.text("settings.editorPath"), text: Binding(
                    get: { draft.editorPath ?? "" },
                    set: { draft.editorPath = $0.isEmpty ? nil : $0 }
                ), prompt: Text(L10n.text("common.textEdit")))
            }
            Section(L10n.text("common.finder")) {
                Menu(L10n.text("settings.openAFormatWithThisApp")) {
                    ForEach(ArchiveFormat.allCases) { format in
                        Button(format.rawValue.uppercased()) { model.setDefaultHandler(for: format) }
                    }
                }
                Text(L10n.text("settings.finderServicesHelp"))
                    .foregroundStyle(Palette.secondary)
            }
        }.formStyle(.grouped)
    }

    private var general: some View {
        Form {
            Section(L10n.text("settings.zipEngine")) {
                LabeledContent(L10n.text("settings.executable")) {
                    HStack {
                        TextField(L10n.text("settings.pathToZip"), text: $draft.executablePath,
                                  prompt: Text(L10n.text("settings.detectAutomatically")))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel(L10n.text("settings.pathToZip"))
                        Button(L10n.text("settings.choose")) {
                            let folder = executable?.deletingLastPathComponent() ?? model.initialFolder
                            model.chooseEngine(initial: folder) { draft.executablePath = $0.path }
                        }
                    }
                }
                if customExecutable.isEmpty {
                    Text(executable?.path ?? L10n.text("settings.noExecutableFoundAutomatically"))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.secondary)
                        .textSelection(.enabled)
                }
                Stepper(value: $draft.threadCount, in: 0...256) {
                    LabeledContent(L10n.text("settings.threads"), value: draft.threadCount == 0 ? L10n.text("creation.automatic") : String(draft.threadCount))
                }
            }
            Section(L10n.text("settings.newArchives")) {
                Picker(L10n.text("settings.format"), selection: $draft.format) {
                    ForEach(ArchiveFormat.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker(L10n.text("settings.compressionLevel"), selection: $draft.compression) {
                    ForEach(Compression.allCases) { Text($0.title).tag($0) }
                }
                if draft.format == .sevenZip {
                    Toggle(L10n.text("settings.solidArchive"), isOn: $draft.solid)
                    Toggle(L10n.text("settings.encryptFileNamesWhenAPasswordIsSet"), isOn: $draft.hideNames)
                }
            }
            Section(L10n.text("commands.extraction")) {
                Picker(L10n.text("settings.whenNamesConflict"), selection: $draft.conflicts) {
                    ForEach(ConflictPolicy.allCases) { Text($0.title).tag($0) }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var commands: some View {
        let options = (try? model.commandOptions(command, settings: draft)) ?? []
        let profile = model.commandProfile(command)
        let invocation = ([executable?.lastPathComponent ?? "7zz", profile.verb] + profile.fixedOptions
                          + options + ["…", "--", L10n.text("settings.archive")]).joined(separator: " ")
        return Form {
            Section(L10n.text("settings.command")) {
                Picker(L10n.text("settings.operation"), selection: $command) {
                    ForEach(SevenZipCommand.allCases) { item in
                        Text(L10n.text("common.titleWithDetail", item.title, item == .preview ? "x -so" : model.commandProfile(item).verb)).tag(item)
                    }
                }
                LabeledContent(L10n.text("settings.commandLine")) {
                    Text(invocation)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                }
                LabeledContent(L10n.text("settings.additionalOptions")) {
                    TextField(L10n.text("settings.additionalOptions"), text: commandOptions, prompt: Text("-bt"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                }
                Text(L10n.text("settings.availableOptions"))
                    .fontWeight(.medium)
                Text(profile.allowedOptions.joined(separator: "   "))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Palette.secondary)
                    .textSelection(.enabled)
            }
            Section(L10n.text("settings.optionReference")) {
                Text(L10n.text("settings.loggingOptionsHelp"))
                if command == .add {
                    Text(L10n.text("settings.sourceOptionsHelp"))
                }
                if command == .add || command == .rename || command == .delete {
                    Text(L10n.text("settings.archiveTimestampHelp"))
                }
            }
            .foregroundStyle(Palette.secondary)
        }
        .formStyle(.grouped)
    }
}

#if DEBUG
#Preview {
    ArchiveSettingsView(model: PreviewFixtures.browser())
}
#endif
