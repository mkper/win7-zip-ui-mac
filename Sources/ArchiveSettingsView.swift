import SwiftUI

struct ArchiveSettingsView: View {
    @ObservedObject var model: BrowserModel
    @State private var draft = ArchiveSettings()
    @State private var command = SevenZipCommand.add
    @State private var saveError: String?

    private var executable: URL? { ArchiveEngine.executable(for: draft) }

    private var validationError: String? {
        if !draft.customExecutable.isEmpty && executable == nil {
            return "Укажите абсолютный путь к исполняемому файлу 7‑Zip."
        }
        if !(0...256).contains(draft.threadCount) {
            return "Укажите число потоков от 0 до 256."
        }
        do {
            for command in SevenZipCommand.allCases { _ = try draft.options(for: command) }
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

    var body: some View {
        VStack(spacing: 0) {
            TabView {
                general.tabItem { Label("Параметры", systemImage: "gearshape") }
                commands.tabItem { Label("Команды", systemImage: "terminal") }
                system.tabItem { Label("Система", systemImage: "desktopcomputer") }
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
                Button("По умолчанию") { draft = ArchiveSettings() }
                Spacer()
                Button("Отменить изменения") { draft = model.settings }
                    .disabled(draft == model.settings)
                Button("Сохранить") {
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
            Section("Редактор") {
                TextField("Путь к редактору", text: Binding(
                    get: { draft.editorPath ?? "" },
                    set: { draft.editorPath = $0.isEmpty ? nil : $0 }
                ), prompt: Text("TextEdit"))
            }
            Section("Finder") {
                Menu("Открывать формат этим приложением") {
                    ForEach(ArchiveFormat.allCases) { format in
                        Button(format.rawValue.uppercased()) { model.setDefaultHandler(for: format) }
                    }
                }
                Text("Архивные команды доступны в меню «Службы» Finder.")
                    .foregroundStyle(Palette.secondary)
            }
        }.formStyle(.grouped)
    }

    private var general: some View {
        Form {
            Section("Движок 7‑Zip") {
                LabeledContent("Исполняемый файл") {
                    HStack {
                        TextField("Путь к движку 7‑Zip", text: $draft.executablePath,
                                  prompt: Text("Автоопределение"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Путь к движку 7‑Zip")
                        Button("Выбрать…") {
                            let folder = executable?.deletingLastPathComponent() ?? ArchiveEngine.initialFolder
                            model.chooseEngine(initial: folder) { draft.executablePath = $0.path }
                        }
                    }
                }
                if draft.customExecutable.isEmpty {
                    Text(executable?.path ?? "Движок не найден автоматически")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.secondary)
                        .textSelection(.enabled)
                }
                Stepper(value: $draft.threadCount, in: 0...256) {
                    LabeledContent("Потоки", value: draft.threadCount == 0 ? "Автоматически" : String(draft.threadCount))
                }
            }
            Section("Новые архивы") {
                Picker("Формат", selection: $draft.format) {
                    ForEach(ArchiveFormat.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Степень сжатия", selection: $draft.compression) {
                    ForEach(Compression.allCases) { Text($0.title).tag($0) }
                }
                if draft.format == .sevenZip {
                    Toggle("Непрерывный архив", isOn: $draft.solid)
                    Toggle("Шифровать имена при заданном пароле", isOn: $draft.hideNames)
                }
            }
            Section("Извлечение") {
                Picker("При совпадении имён", selection: $draft.conflicts) {
                    ForEach(ConflictPolicy.allCases) { Text($0.title).tag($0) }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var commands: some View {
        let options = (try? draft.options(for: command)) ?? []
        let invocation = ([executable?.lastPathComponent ?? "7zz", command.verb] + command.fixedOptions
                          + options + ["…", "--", "«архив»"]).joined(separator: " ")
        return Form {
            Section("Команда") {
                Picker("Операция", selection: $command) {
                    ForEach(SevenZipCommand.allCases) { item in
                        Text("\(item.title) (\(item == .preview ? "x -so" : item.verb))").tag(item)
                    }
                }
                LabeledContent("Вызов") {
                    Text(invocation)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                }
                LabeledContent("Дополнительные ключи") {
                    TextField("Дополнительные ключи", text: commandOptions, prompt: Text("-bt"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                }
                Text("Доступные ключи")
                    .fontWeight(.medium)
                Text(command.allowedOptions.joined(separator: "   "))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Palette.secondary)
                    .textSelection(.enabled)
            }
            Section("Назначение ключей") {
                Text("-bb: уровень журнала, -bt: время выполнения, -mmt: число потоков.")
                if command == .add {
                    Text("-ssp: сохранить время последнего доступа, -ssw: включить файлы, открытые на запись.")
                }
                if command == .add || command == .rename || command == .delete {
                    Text("-stl: взять дату архива из последнего изменённого файла.")
                }
            }
            .foregroundStyle(Palette.secondary)
        }
        .formStyle(.grouped)
    }
}
