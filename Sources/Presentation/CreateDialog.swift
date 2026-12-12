import Arc7zDomain
import Arc7zLocalization
import SwiftUI

struct CreateDialog: View {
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
        return model.itemExists(output)
            || (volumes?.isEmpty == false && model.itemExists(output.appendingPathExtension("001")))
    }
    private var validPassword: Bool {
        format == .zip ? ArchiveNaming.validateZIPPassword(password) : ArchiveNaming.validatePassword(password)
    }
    private var valid: Bool {
        validName(cleanedName) && !exists && validVolume && validAdvanced
            && (!format.supportsEncryption || (password == confirm && validPassword))
            && (!format.singleFile || request.names.count == 1)
    }

    var body: some View {
        DialogFrame(title: L10n.text("browser.addToArchive"),
                    subtitle: request.names.count == 1 ? request.names[0] : L10n.text("browser.selectedItems", request.names.count),
                    icon: "archivebox", width: 540) {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    fieldLabel(L10n.text("dialog.archiveName"))
                    HStack(spacing: 6) {
                        TextField(L10n.text("dialog.archiveName"), text: $name)
                            .textFieldStyle(.roundedBorder)
                            .focused($nameFocused)
                        if !cleanedName.lowercased().hasSuffix("." + outputExtension) {
                            Text("." + outputExtension).foregroundStyle(Palette.secondary).monospaced()
                        }
                    }
                }
                GridRow {
                    fieldLabel(L10n.text("dialog.saveTo"))
                    FolderField(title: L10n.text("dialog.archiveFolder"), model: model, folder: $destination)
                }
                GridRow {
                    fieldLabel(L10n.text("settings.format"))
                    Picker(L10n.text("settings.format"), selection: $format) {
                        ForEach(ArchiveFormat.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 155)
                }
                GridRow {
                    fieldLabel(L10n.text("dialog.compression"))
                    Picker(L10n.text("settings.compressionLevel"), selection: $level) {
                        ForEach(Compression.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 155)
                }
                GridRow {
                    fieldLabel(L10n.text("dialog.compressionMethod"))
                    if level == .store {
                        Text(CompressionMethod.copy.title).foregroundStyle(Palette.secondary)
                    } else {
                        Picker(L10n.text("dialog.compressionMethod"), selection: $method) {
                            ForEach(methods) { item in
                                Text(methodLabel(item)).tag(item)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 205)
                    }
                }
                GridRow {
                    fieldLabel(L10n.text("dialog.dictionarySize"))
                    if dictionarySizes.isEmpty {
                        Text(FileRow.formattedSize(effectiveMethod.fixedDictionary)).foregroundStyle(Palette.secondary)
                    } else {
                        Picker(L10n.text("dialog.dictionarySize"), selection: $dictionarySize) {
                            Text(L10n.text("creation.automatic")).tag(nil as Int64?)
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
                        Toggle(L10n.text("settings.solidArchive"), isOn: $solid)
                    }
                }
                GridRow {
                    fieldLabel(L10n.text("dialog.splitIntoVolumes"))
                    HStack(spacing: 8) {
                        TextField(L10n.text("dialog.volumeSize"), text: $volumeText, prompt: Text(L10n.text("dialog.singleVolume")))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 155)
                            .help(L10n.text("dialog.volumeSequenceHelp"))
                        if let first = volumes?.first {
                            Text(L10n.text(volumes?.count == 1 ? "dialog.volume" : "dialog.firstVolume",
                                           FileRow.formattedSize(first.bytes)))
                                .foregroundStyle(Palette.secondary)
                        } else if validVolume {
                            Text(L10n.text("dialog.volumeExample")).foregroundStyle(Palette.secondary)
                        }
                    }
                }
                advancedOptions.gridCellColumns(2)
                if format.supportsEncryption {
                    Divider().gridCellColumns(2)
                    GridRow {
                        fieldLabel(L10n.text("dialog.password"))
                        passwordField(L10n.text("dialog.optional"), text: $password)
                    }
                    if !password.isEmpty {
                        GridRow {
                            fieldLabel(L10n.text("dialog.confirmPassword"))
                            passwordField(L10n.text("dialog.confirmPassword"), text: $confirm)
                        }
                        GridRow {
                            Color.clear.frame(width: 1, height: 1)
                            HStack {
                                Toggle(L10n.text("dialog.showPassword"), isOn: $showPassword)
                                if format == .sevenZip { Toggle(L10n.text("dialog.encryptFileNames"), isOn: $hideNames) }
                            }
                        }
                        if format == .zip {
                            GridRow {
                                fieldLabel(L10n.text("dialog.zipEncryption"))
                                Picker(L10n.text("dialog.zipEncryption"), selection: $encryption) {
                                    ForEach(ArchiveEncryption.allCases) { Text($0.rawValue).tag($0) }
                                }.labelsHidden()
                            }
                        }
                    }
                }
                if format.singleFile && request.names.count != 1 {
                    Text(L10n.text("dialog.thisFormatRequiresOneFile"))
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if !validVolume {
                    Text(L10n.text("dialog.separateTheSizesWithSpacesForExampleMM"))
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if outputExtension == "command", volumes?.isEmpty == false {
                    Text(L10n.text("dialog.selfExtractingArchivesUseASingleVolume"))
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if !validAdvanced {
                    Text(L10n.text("dialog.checkTheWordSizeThreadCountAndMemoryOr"))
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if exists {
                    Text(L10n.text("dialog.archiveNameConflict"))
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if format.supportsEncryption && !validPassword {
                    Text(format == .zip
                         ? L10n.text("dialog.useAtMostPrintableAsciiCharactersForZip")
                         : L10n.text("dialog.useUpToBytesOnOneLine"))
                        .foregroundStyle(.red).gridCellColumns(2)
                } else if format.supportsEncryption && !confirm.isEmpty && password != confirm {
                    Text(L10n.text("dialog.passwordsDoNotMatch")).foregroundStyle(.red).gridCellColumns(2)
                }
            }
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: L10n.text("dialog.createArchive"), enabled: valid) {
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
        DisclosureGroup(L10n.text("dialog.advancedOptions"), isExpanded: $advanced) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if effectiveMethod.wordSizes != nil {
                        optionField(effectiveMethod == .ppmd ? L10n.text("dialog.modelOrder") : L10n.text("dialog.wordSize"), $word)
                    }
                    if format == .sevenZip && solid { optionField(L10n.text("dialog.solidBlockSize"), $solidSize) }
                    if format == .sevenZip {
                        Toggle(L10n.text("dialog.selfExtractingCommandFile"), isOn: $selfExtracting)
                            .help(L10n.text("dialog.launchingThisFileRequiresZipOnMacos"))
                    }
                    optionField(L10n.text("settings.threads"), $threads)
                    if [.sevenZip, .zip, .xz].contains(format) { optionField(L10n.text("dialog.memoryLimit"), $memory) }
                    if !format.singleFile { Toggle(L10n.text("dialog.storeFileNamesOnly"), isOn: $flatten) }
                    if [.sevenZip, .tar, .wim].contains(format) { Toggle(L10n.text("dialog.storeHardLinks"), isOn: $hardLinks) }
                    if format.supportsEncryption {
                        Toggle(L10n.text("dialog.preserveAccessTime"), isOn: $accessTime)
                        Toggle(L10n.text("dialog.preserveCreationTime"), isOn: $creationTime)
                    }
                    Toggle(L10n.text("dialog.includeFilesOpenForWriting"), isOn: $shared)
                    Toggle(L10n.text("dialog.moveSourceFilesToTheTrashAfterCreation"), isOn: $trashSources)
                }.padding(.vertical, 8)
            }.frame(height: 190)
        }
    }

    /// Показывает именованное текстовое поле расширенного параметра сжатия.
    private func optionField(_ label: String, _ text: Binding<String>) -> some View {
        LabeledContent(label) {
            TextField(L10n.text("creation.automatic"), text: text).textFieldStyle(.roundedBorder).frame(width: 125)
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
        if item == .automatic { return L10n.text("dialog.automatic", item.effective(for: format, level: level).title) }
        return item.title
    }
}

#if DEBUG
#Preview {
    let model = PreviewFixtures.browser()
    CreateDialog(model: model, request: .init(source: PreviewFixtures.folder, names: ["Report.txt"],
                                            initialName: "Report", initialDestination: PreviewFixtures.folder,
                                            panel: model.primary))
}
#endif
