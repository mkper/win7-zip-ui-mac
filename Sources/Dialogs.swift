import AppKit
import Quartz
import SwiftUI

struct DialogView: View {
    @ObservedObject var model: BrowserModel
    let dialog: BrowserDialog

    var body: some View {
        switch dialog {
        case .create(let request): CreateDialog(model: model, request: request)
        case .extract(let request): ExtractDialog(model: model, request: request)
        case .password(let request): PasswordDialog(model: model, request: request)
        case .rename(let request): NameDialog(model: model, request: request)
        case .confirm(let request):
            DialogFrame(title: request.title, subtitle: request.detail, icon: "exclamationmark.triangle") {
                EmptyView()
            } buttons: {
                CancelButton { model.dialog = nil }
                Button(request.button, role: .destructive) {
                    model.dismissDialog(then: request.submit)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
        case .info(let request): InfoDialog(model: model, request: request)
        case .preview(let request): PreviewDialog(model: model, request: request)
        case .transfer(let request): TransferDialog(model: model, request: request)
        case .progress(let request): ArchiveProgressDialog(model: model, request: request)
        case .tools(let request): FileToolDialog(model: model, request: request)
        case .report(let request): ReportDialog(model: model, request: request)
        case .editor(let request): EditorDialog(model: model, request: request)
        }
    }
}

private struct DialogFrame<Content: View, Buttons: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    var width: CGFloat = 490
    @ViewBuilder let content: () -> Content
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 13) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 43, height: 43)
                    .background(Palette.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 19, weight: .semibold))
                        .lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .foregroundStyle(Palette.secondary)
                            .lineLimit(3)
                            .truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(22)

            content()
                .padding(.horizontal, 22)
            HStack(spacing: 9) {
                Spacer()
                buttons()
            }
            .padding(20)
        }
        .frame(width: width)
        .background(Palette.window)
        .tint(Palette.accent)
    }
}

private struct CancelButton: View {
    let cancel: () -> Void

    var body: some View {
        Button("Отмена", role: .cancel, action: cancel)
            .keyboardShortcut(.cancelAction)
    }
}

private struct MainButton: View {
    let title: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(!enabled)
    }
}

private struct FolderField: View {
    let title: String
    let model: BrowserModel
    @Binding var folder: URL

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "folder").foregroundStyle(Palette.accent)
            Text(folder.path)
                .truncationMode(.middle)
                .lineLimit(1)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(folder.path)
            Button("Выбрать…") {
                model.chooseFolder(title: title, initial: folder) { folder = $0 }
            }
        }
    }
}

private struct CreateDialog: View {
    let model: BrowserModel
    let request: CreateRequest
    @State private var name: String
    @State private var destination: URL
    @State private var format: ArchiveFormat
    @State private var level: Compression
    @State private var method = CompressionMethod.automatic
    @State private var dictionarySize: Int64?
    @State private var volumeText = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var hideNames: Bool
    @State private var solid: Bool
    @State private var solidSize = ""
    @State private var memory = ""
    @State private var threads = ""
    @State private var word = ""
    @State private var advanced = false
    @State private var shared = false
    @State private var trashSources = false
    @State private var flatten = false
    @State private var hardLinks = false
    @State private var accessTime = false
    @State private var creationTime = false
    @State private var showPassword = false
    @State private var selfExtracting = false
    @State private var encryption = ArchiveEncryption.aes256
    @FocusState private var nameFocused: Bool

    /// Заполняет параметры создания из исходного запроса и сохранённых настроек.
    init(model: BrowserModel, request: CreateRequest) {
        self.model = model
        self.request = request
        _name = State(initialValue: request.initialName)
        _destination = State(initialValue: request.initialDestination)
        _format = State(initialValue: model.settings.format)
        _level = State(initialValue: model.settings.compression)
        _hideNames = State(initialValue: model.settings.hideNames)
        _solid = State(initialValue: model.settings.solid)
    }

    private var cleanedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var outputExtension: String { format == .sevenZip && selfExtracting ? "command" : format.rawValue }
    private var filename: String {
        cleanedName.lowercased().hasSuffix("." + outputExtension)
            ? cleanedName : cleanedName + "." + outputExtension
    }
    private var methods: [CompressionMethod] { CompressionMethod.available(for: format) }
    private var effectiveMethod: CompressionMethod { method.effective(for: format, level: level) }
    private var dictionarySizes: [Int64] { effectiveMethod.dictionarySizes(for: format) }
    private var volumes: [ArchiveVolumeSize]? { ArchiveVolumeSize.series(volumeText) }
    private var validVolume: Bool { volumes != nil }
    private var validAdvanced: Bool {
        let validWord = word.isEmpty || Int(word).map { effectiveMethod.wordSizes?.contains($0) == true } == true
        let validThreads = threads.isEmpty || Int(threads).map { (1...256).contains($0) } == true
        return validWord && validThreads && (memory.isEmpty || ArchiveVolumeSize(memory) != nil)
            && (solidSize.isEmpty || ArchiveVolumeSize(solidSize) != nil)
            && (outputExtension != "command" || volumes?.isEmpty == true)
    }
    private var exists: Bool {
        guard validName(cleanedName) else { return false }
        let output = destination.appendingPathComponent(filename)
        return ArchiveEngine.itemExists(output)
            || (volumes?.isEmpty == false && ArchiveEngine.itemExists(output.appendingPathExtension("001")))
    }
    private var validPassword: Bool {
        format == .zip ? ArchiveEngine.validateZIPPassword(password) : ArchiveEngine.validatePassword(password)
    }
    private var valid: Bool {
        validName(cleanedName) && !exists && validVolume && validAdvanced
            && (!format.supportsEncryption || (password == confirm && validPassword))
            && (!format.singleFile || request.names.count == 1)
    }

    var body: some View {
        DialogFrame(title: "Добавить в архив",
                    subtitle: request.names.count == 1 ? request.names[0] : "Выбрано объектов: \(request.names.count)",
                    icon: "archivebox", width: 540) {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    fieldLabel("Имя архива")
                    HStack(spacing: 6) {
                        TextField("Имя архива", text: $name)
                            .textFieldStyle(.roundedBorder)
                            .focused($nameFocused)
                        if !cleanedName.lowercased().hasSuffix("." + outputExtension) {
                            Text("." + outputExtension).foregroundStyle(Palette.secondary).monospaced()
                        }
                    }
                }
                GridRow {
                    fieldLabel("Сохранить в")
                    FolderField(title: "Папка для архива", model: model, folder: $destination)
                }
                GridRow {
                    fieldLabel("Формат")
                    Picker("Формат", selection: $format) {
                        ForEach(ArchiveFormat.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 155)
                }
                GridRow {
                    fieldLabel("Сжатие")
                    Picker("Степень сжатия", selection: $level) {
                        ForEach(Compression.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 155)
                }
                GridRow {
                    fieldLabel("Метод сжатия")
                    if level == .store {
                        Text(CompressionMethod.copy.title).foregroundStyle(Palette.secondary)
                    } else {
                        Picker("Метод сжатия", selection: $method) {
                            ForEach(methods) { item in
                                Text(methodLabel(item)).tag(item)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 205)
                    }
                }
                GridRow {
                    fieldLabel("Размер словаря")
                    if dictionarySizes.isEmpty {
                        Text(FileRow.formattedSize(effectiveMethod.fixedDictionary)).foregroundStyle(Palette.secondary)
                    } else {
                        Picker("Размер словаря", selection: $dictionarySize) {
                            Text("Автоматически").tag(nil as Int64?)
                            ForEach(dictionarySizes, id: \.self) { size in
                                Text(FileRow.formattedSize(size)).tag(size as Int64?)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 155)
                    }
                }
                if format == .sevenZip {
                    GridRow {
                        Color.clear.frame(width: 1, height: 1)
                        Toggle("Непрерывный архив", isOn: $solid)
                    }
                }
                GridRow {
                    fieldLabel("Разбить на тома")
                    HStack(spacing: 8) {
                        TextField("Размер тома", text: $volumeText, prompt: Text("Без разбиения"))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 155)
                            .help("Например, 100M или 100M 200M. Последний размер повторяется.")
                        if let first = volumes?.first {
                            Text(FileRow.formattedSize(first.bytes) + (volumes?.count == 1 ? " / том" : " / первый том"))
                                .foregroundStyle(Palette.secondary)
                        } else if validVolume {
                            Text("Например, 100M").foregroundStyle(Palette.secondary)
                        }
                    }
                }
                advancedOptions.gridCellColumns(2)
                if format.supportsEncryption {
                    Divider().gridCellColumns(2)
                    GridRow {
                        fieldLabel("Пароль")
                        passwordField("Необязательно", text: $password)
                    }
                    if !password.isEmpty {
                        GridRow {
                            fieldLabel("Повтор пароля")
                            passwordField("Повтор пароля", text: $confirm)
                        }
                        GridRow {
                            Color.clear.frame(width: 1, height: 1)
                            HStack {
                                Toggle("Показать пароль", isOn: $showPassword)
                                if format == .sevenZip { Toggle("Шифровать имена", isOn: $hideNames) }
                            }
                        }
                        if format == .zip {
                            GridRow {
                                fieldLabel("Шифрование ZIP")
                                Picker("Шифрование ZIP", selection: $encryption) {
                                    ForEach(ArchiveEncryption.allCases) { Text($0.rawValue).tag($0) }
                                }.labelsHidden()
                            }
                        }
                    }
                }
                if format.singleFile && request.names.count != 1 {
                    Text("Для этого формата нужен один файл.")
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if !validVolume {
                    Text("Укажите размеры через пробел, например 100M 200M.")
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if outputExtension == "command", volumes?.isEmpty == false {
                    Text("Самораспаковывающийся файл создаётся в один том.")
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if !validAdvanced {
                    Text("Проверьте размер слова, потоки и размеры памяти или блока.")
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if exists {
                    Text("В этой папке уже есть архив или том с таким именем.")
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if format.supportsEncryption && !validPassword {
                    Text(format == .zip
                         ? "Для ZIP используйте до 99 латинских букв, цифр и знаков ASCII."
                         : "Используйте до 256 байт в одной строке.")
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if format.supportsEncryption && !confirm.isEmpty && password != confirm {
                    Text("Пароли не совпадают.").foregroundStyle(.red).gridCellColumns(2)
                }
            }
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: "Создать архив", enabled: valid) {
                let parts = volumes ?? []
                let options = ArchiveCreationOptions(
                    format: format, compression: level, method: method,
                    dictionarySize: dictionarySize.flatMap { dictionarySizes.contains($0) ? $0 : nil },
                    volumeSize: parts.first, additionalVolumes: Array(parts.dropFirst()), hideNames: hideNames, solid: solid,
                    wordSize: Int(word), solidSize: ArchiveVolumeSize(solidSize), threads: Int(threads),
                    memoryLimit: [.sevenZip, .zip, .xz].contains(format) ? ArchiveVolumeSize(memory) : nil,
                    encryption: encryption, sharedFiles: shared, trashSources: trashSources,
                    flatten: !format.singleFile && flatten, storeHardLinks: hardLinks,
                    preserveAccessTime: accessTime, preserveCreationTime: creationTime,
                    selfExtracting: outputExtension == "command"
                )
                let selectedPassword = format.supportsEncryption ? password : ""
                model.dismissDialog {
                    model.create(request, name: cleanedName, destination: destination, options: options, password: selectedPassword)
                }
            }
        }
        .onAppear { nameFocused = true }
        .onChange(of: methods) { _, available in
            if !available.contains(method) { method = .automatic }
        }
        .onChange(of: dictionarySizes) { _, sizes in
            if let dictionarySize, !sizes.contains(dictionarySize) { self.dictionarySize = nil }
        }
        .onChange(of: effectiveMethod) { _, _ in word = "" }
    }

    private var advancedOptions: some View {
        DisclosureGroup("Дополнительные параметры", isExpanded: $advanced) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if effectiveMethod.wordSizes != nil {
                        optionField(effectiveMethod == .ppmd ? "Порядок модели" : "Размер слова", $word)
                    }
                    if format == .sevenZip && solid { optionField("Размер непрерывного блока", $solidSize) }
                    if format == .sevenZip {
                        Toggle("Самораспаковывающийся файл .command", isOn: $selfExtracting)
                            .help("Для запуска на macOS нужен установленный движок 7‑Zip.")
                    }
                    optionField("Потоки", $threads)
                    if [.sevenZip, .zip, .xz].contains(format) { optionField("Лимит памяти", $memory) }
                    if !format.singleFile { Toggle("Сохранять только имена файлов", isOn: $flatten) }
                    if [.sevenZip, .tar, .wim].contains(format) { Toggle("Сохранять жёсткие ссылки", isOn: $hardLinks) }
                    if format.supportsEncryption {
                        Toggle("Сохранять время доступа", isOn: $accessTime)
                        Toggle("Сохранять время создания", isOn: $creationTime)
                    }
                    Toggle("Включать файлы, открытые на запись", isOn: $shared)
                    Toggle("Перенести исходники в Корзину после создания", isOn: $trashSources)
                }.padding(.vertical, 8)
            }.frame(height: 190)
        }
    }

    /// Показывает именованное текстовое поле расширенного параметра сжатия.
    private func optionField(_ label: String, _ text: Binding<String>) -> some View {
        LabeledContent(label) {
            TextField("Автоматически", text: text).textFieldStyle(.roundedBorder).frame(width: 125)
        }
    }

    /// Создаёт обычное или защищённое поле в зависимости от видимости пароля.
    @ViewBuilder
    private func passwordField(_ prompt: String, text: Binding<String>) -> some View {
        if showPassword { TextField(prompt, text: text).textFieldStyle(.roundedBorder) }
        else { SecureField(prompt, text: text).textFieldStyle(.roundedBorder) }
    }

    /// Формирует подпись метода сжатия с учётом автоматического выбора.
    private func methodLabel(_ item: CompressionMethod) -> String {
        if item == .automatic { return "Автоматически (\(item.effective(for: format, level: level).title))" }
        return item.title
    }
}

private struct ExtractDialog: View {
    let model: BrowserModel
    let request: ExtractRequest
    @State private var destination: URL
    @State private var onlySelection: Bool
    @State private var policy: ConflictPolicy
    @State private var pathMode = ArchivePathMode.full
    @State private var eliminateRoot = false
    @State private var restoreLinks = false

    /// Устанавливает направление извлечения и правило конфликтов из запроса и настроек.
    init(model: BrowserModel, request: ExtractRequest) {
        self.model = model
        self.request = request
        _destination = State(initialValue: request.initialDestination)
        _onlySelection = State(initialValue: !request.selected.isEmpty)
        _policy = State(initialValue: model.settings.conflicts)
    }

    var body: some View {
        DialogFrame(title: "Извлечь файлы",
                    subtitle: request.remaining.isEmpty ? request.archive.lastPathComponent : "Архивов: \(request.remaining.count + 1)",
                    icon: "arrow.down.to.line") {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    fieldLabel("Извлечь в")
                    FolderField(title: "Папка для извлечения", model: model, folder: $destination)
                }
                GridRow {
                    fieldLabel("Файлы")
                    Picker("Файлы", selection: $onlySelection) {
                        Text("Весь архив").tag(false)
                        if !request.selected.isEmpty { Text("Только выбранные (\(request.selected.count))").tag(true) }
                    }
                    .labelsHidden()
                    .frame(width: 204, alignment: .leading)
                }
                GridRow {
                    fieldLabel("При совпадении имён")
                    Picker("При совпадении имён", selection: $policy) {
                        ForEach(ConflictPolicy.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 204, alignment: .leading)
                }
                GridRow {
                    fieldLabel("Пути")
                    Picker("Пути", selection: $pathMode) {
                        ForEach(ArchivePathMode.allCases) { Text($0.rawValue).tag($0) }
                    }.labelsHidden()
                }
                if pathMode == .full {
                    GridRow {
                        Color.clear.frame(width: 1, height: 1)
                        Toggle("Убрать повтор корневой папки", isOn: $eliminateRoot)
                    }
                    GridRow {
                        Color.clear.frame(width: 1, height: 1)
                        Toggle("Восстановить относительные ссылки", isOn: $restoreLinks)
                    }
                }
            }
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: "Извлечь") {
                model.dismissDialog {
                    model.extract(request, destination: destination, onlySelection: onlySelection, policy: policy,
                                  pathMode: pathMode, eliminateRoot: eliminateRoot, restoreLinks: restoreLinks)
                }
            }
        }
    }
}

private struct PasswordDialog: View {
    let model: BrowserModel
    let request: PasswordRequest
    @State private var password = ""
    @State private var shown = false
    @FocusState private var focused: Bool

    var body: some View {
        DialogFrame(title: request.retry ? "Проверьте пароль" : "Введите пароль",
                    subtitle: request.archive.lastPathComponent, icon: "lock", width: 395) {
            VStack(alignment: .leading) {
                if shown { TextField("Пароль архива", text: $password).textFieldStyle(.roundedBorder).focused($focused) }
                else { SecureField("Пароль архива", text: $password).textFieldStyle(.roundedBorder).focused($focused) }
                Toggle("Показать пароль", isOn: $shown)
            }
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: "Продолжить", enabled: !password.isEmpty && ArchiveEngine.validatePassword(password)) {
                model.dismissDialog { request.submit(password) }
            }
        }
        .onAppear { focused = true }
    }
}

private struct NameDialog: View {
    let model: BrowserModel
    let request: NameRequest
    @State private var name: String
    @FocusState private var focused: Bool

    /// Заполняет поле имени или маски данными запроса.
    init(model: BrowserModel, request: NameRequest) {
        self.model = model
        self.request = request
        _name = State(initialValue: request.oldName)
    }

    var body: some View {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        DialogFrame(title: request.title, subtitle: "", icon: "pencil", width: 390) {
            TextField(request.acceptsPattern ? "Например, *.txt" : "Имя", text: $name)
                .textFieldStyle(.roundedBorder).focused($focused)
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: request.acceptsPattern ? "Применить" : "Сохранить",
                       enabled: cleaned != request.oldName && (request.acceptsPattern ? !cleaned.isEmpty : validName(cleaned))) {
                model.dismissDialog { request.submit(cleaned) }
            }
        }
        .onAppear { focused = true }
    }
}

private struct TransferDialog: View {
    let model: BrowserModel
    let request: TransferRequest
    @State private var destination: URL
    @State private var policy = ConflictPolicy.ask

    /// Заполняет диалог копирования или перемещения исходным каталогом назначения.
    init(model: BrowserModel, request: TransferRequest) {
        self.model = model
        self.request = request
        _destination = State(initialValue: request.initialDestination)
    }

    var body: some View {
        let title = request.move ? "Переместить объекты" : "Копировать объекты"
        DialogFrame(title: title,
                    subtitle: request.items.count == 1 ? request.items[0].name : "Выбрано объектов: \(request.items.count)",
                    icon: request.move ? "arrow.right" : "document.on.document") {
            VStack(alignment: .leading, spacing: 10) {
                FolderField(title: "Папка назначения", model: model, folder: $destination)
                Picker("При совпадении имён", selection: $policy) {
                    ForEach(ConflictPolicy.allCases) { Text($0.title).tag($0) }
                }
            }
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: request.move ? "Переместить" : "Копировать") {
                model.dismissDialog { model.transfer(request, to: destination, policy: policy) }
            }
        }
    }
}

private struct InfoDialog: View {
    let model: BrowserModel
    let request: InfoRequest

    var body: some View {
        DialogFrame(title: request.title, subtitle: request.subtitle, icon: request.icon) {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 11) {
                ForEach(request.fields.indices, id: \.self) { index in
                    let field = request.fields[index]
                    GridRow {
                        fieldLabel(field.0)
                        Text(field.1)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(13)
            .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 8))
        } buttons: {
            Button("Закрыть") { model.dialog = nil }
                .keyboardShortcut(.defaultAction)
        }
    }
}

struct ProblemView: View {
    let problem: BrowserProblem
    let dismiss: () -> Void
    @State private var expanded = false

    var body: some View {
        DialogFrame(title: "Не удалось выполнить операцию", subtitle: problem.title,
                    icon: "exclamationmark.triangle", width: 500) {
            if let detail = problem.detail, !detail.isEmpty {
                DisclosureGroup("Подробности", isExpanded: $expanded) {
                    ScrollView {
                        Text(detail.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(height: 155)
                    .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 7))
                    .padding(.top, 6)
                }
            }
        } buttons: {
            Button("Закрыть", action: dismiss).keyboardShortcut(.defaultAction)
        }
    }
}

private struct PreviewDialog: View {
    let model: BrowserModel
    let request: PreviewRequest

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(request.title, systemImage: "doc")
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if case .local(let url) = request.content {
                    Button("Открыть в программе") { NSWorkspace.shared.open(url) }
                } else {
                    Text("Просмотр из архива")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.secondary)
                }
                Button("Закрыть") { model.dialog = nil }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(13)
            Divider()
            switch request.content {
            case .local(let url):
                QuickLookView(url: url)
            case .archive(let preview):
                ArchivePreviewView(preview: preview, name: request.title)
            }
        }
        .frame(width: 680, height: 480)
        .background(Palette.window)
    }
}

private struct ArchiveProgressDialog: View {
    let model: BrowserModel
    let request: ArchiveProgressRequest
    @State private var applyToAll = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let status = request.progress.snapshot
            DialogFrame(title: request.title, subtitle: request.archiveName, icon: "archivebox", width: 540) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(status.paused ? "На паузе" : status.phase.rawValue)
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text(status.percent.map { "\($0)%" } ?? "—")
                            .font(.system(size: 25, weight: .semibold))
                            .monospacedDigit()
                    }
                    if let percent = status.percent {
                        ProgressView(value: Double(percent), total: 100)
                            .accessibilityLabel("Ход операции")
                    } else {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .accessibilityLabel("Подготовка")
                    }
                    Divider().padding(.vertical, 2)
                    HStack(spacing: 24) {
                        metric("Скорость", speedLabel(status.bytesPerSecond))
                        metric("Осталось", timeLabel(status.secondsRemaining))
                        metric("Прошло", timeLabel(status.elapsed.rounded(.down)))
                    }
                    HStack(spacing: 24) {
                        metric("Обработано", sizeLabel(status.processed))
                        metric("Общий объём", sizeLabel(status.total))
                        metric("Файлы", status.files.map(String.init) ?? "—")
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Текущий файл")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.secondary)
                        Text(status.file ?? "—")
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(status.file ?? "")
                    }
                    if let conflict = request.conflicts.pending {
                        Divider()
                        Text("Файл уже существует").fontWeight(.semibold)
                        Text(conflict.path).lineLimit(2).textSelection(.enabled)
                        Toggle("Применить ко всем совпадениям", isOn: $applyToAll)
                        HStack {
                            Menu("Выбрать действие") {
                                ForEach(ConflictPolicy.allCases.filter { $0 != .ask }) { policy in
                                    Button(policy.title) { request.conflicts.choose(policy, applyToAll: applyToAll) }
                                }
                            }
                        }
                    }
                }
            } buttons: {
                Button("В фоне", action: model.backgroundProgress)
                    .disabled(request.conflicts.pending != nil)
                Button(status.paused ? "Продолжить" : "Пауза", action: model.togglePause)
                    .disabled(status.phase != .compressing && status.phase != .extracting)
                Button("Отменить", action: model.cancel)
                    .keyboardShortcut(.cancelAction)
                    .disabled(status.phase == .cancelling || status.phase == .complete)
            }
        }
        .onAppear { request.hasAppeared = true }
        .interactiveDismissDisabled()
    }

    /// Отображает одну подписанную метрику в окне прогресса.
    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.system(size: 11)).foregroundStyle(Palette.secondary)
            Text(value).font(.system(size: 15, weight: .medium)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Форматирует известную скорость в человекочитаемых единицах за секунду.
    private func speedLabel(_ speed: Double?) -> String {
        guard let speed, speed >= 0, speed < Double(Int64.max) else { return "—" }
        return FileRow.formattedSize(Int64(speed)) + "/с"
    }

    /// Форматирует объём данных в той же шкале, что и размеры файлов.
    private func sizeLabel(_ size: Double?) -> String {
        guard let size, size >= 0, size < Double(Int64.max) else { return "—" }
        return FileRow.formattedSize(Int64(size))
    }

    /// Преобразует длительность в часы, минуты и секунды.
    private func timeLabel(_ remaining: Double?) -> String {
        guard let remaining, remaining >= 0, ceil(remaining) < Double(Int64.max) else { return "—" }
        let seconds = Int64(ceil(remaining))
        return String(format: "%02lld:%02lld:%02lld", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}

private struct FileToolDialog: View {
    let model: BrowserModel
    let request: ToolRequest
    @State private var folder: URL
    @State private var input: String
    @State private var method = HashMethod.sha256

    /// Устанавливает папку и начальное значение формы файлового инструмента.
    init(model: BrowserModel, request: ToolRequest) {
        self.model = model
        self.request = request
        _folder = State(initialValue: request.initial)
        _input = State(initialValue: request.tool == .makeChecksum ? "checksums.sha256" : request.initialValue)
    }

    private var cleaned: String { request.tool == .comment ? input : input.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool {
        switch request.tool {
        case .split: ArchiveVolumeSize(cleaned) != nil
        case .makeChecksum, .symbolicLink, .hardLink: validName(cleaned)
        default: true
        }
    }

    var body: some View {
        DialogFrame(title: request.tool.rawValue,
                    subtitle: request.items.count == 1 ? request.items[0].lastPathComponent : "Файлов: \(request.items.count)",
                    icon: "wrench.and.screwdriver") {
            VStack(alignment: .leading, spacing: 12) {
                switch request.tool {
                case .split:
                    FolderField(title: "Папка для частей", model: model, folder: $folder)
                    TextField("Размер части, например 100M", text: $input).textFieldStyle(.roundedBorder)
                case .join:
                    FolderField(title: "Папка для файла", model: model, folder: $folder)
                case .hash:
                    Picker("Алгоритм", selection: $method) {
                        ForEach(HashMethod.allCases) { Text($0.rawValue).tag($0) }
                    }
                case .makeChecksum:
                    TextField("Имя файла контрольных сумм", text: $input).textFieldStyle(.roundedBorder)
                case .comment:
                    TextField("Комментарий", text: $input, axis: .vertical)
                        .textFieldStyle(.roundedBorder).lineLimit(3...5)
                case .symbolicLink, .hardLink:
                    FolderField(title: "Папка для ссылки", model: model, folder: $folder)
                    TextField("Имя ссылки", text: $input).textFieldStyle(.roundedBorder)
                case .compare, .verifyChecksum:
                    EmptyView()
                }
            }
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: "Выполнить", enabled: valid) {
                model.dismissDialog { model.executeTool(request, folder: folder, input: cleaned, method: method) }
            }
        }
    }
}

private struct ReportDialog: View {
    let model: BrowserModel
    let request: ReportRequest

    var body: some View {
        DialogFrame(title: request.title, subtitle: "", icon: "list.bullet.rectangle", width: 660) {
            ScrollView([.horizontal, .vertical]) {
                Text(request.text)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }.frame(height: 265)
        } buttons: {
            Button("Скопировать") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(request.text, forType: .string)
            }
            MainButton(title: "Закрыть") { model.dialog = nil }
        }
    }
}

private struct EditorDialog: View {
    let model: BrowserModel
    let request: EditorRequest

    var body: some View {
        DialogFrame(title: "Правка файла из архива", subtitle: request.name, icon: "pencil") {
            Text("Сохраните правки в редакторе и запишите файл обратно в архив.")
                .foregroundStyle(Palette.secondary)
        } buttons: {
            Button("Открыть редактор") { model.launchEditor(request.file) }
            CancelButton { model.dialog = nil }
            MainButton(title: "Записать в архив") { model.dismissDialog { model.commitEditor(request) } }
        }
    }
}

private struct QuickLookView: NSViewRepresentable {
    let url: URL

    /// Создаёт представление Quick Look для локального файла.
    func makeNSView(context: Context) -> QLPreviewView {
        let preview = QLPreviewView(frame: .zero, style: .normal)!
        preview.previewItem = url as NSURL
        preview.shouldCloseWithWindow = false
        return preview
    }

    /// Обновляет путь предпросмотра Quick Look при смене выбранного файла.
    func updateNSView(_ view: QLPreviewView, context: Context) {
        if (view.previewItem as? NSURL) != url as NSURL { view.previewItem = url as NSURL }
    }
}

/// Оформляет подпись поля в диалоге.
private func fieldLabel(_ name: String) -> some View {
    Text(name).foregroundStyle(Palette.secondary).gridColumnAlignment(.trailing)
}

/// Проверяет допустимость имени одного файлового объекта.
private func validName(_ name: String) -> Bool {
    !name.isEmpty && name != "." && name != ".."
        && !name.contains(where: { $0 == "/" || $0 == "\\" || $0 == ":" || $0 == "\0" || $0.isNewline })
}
