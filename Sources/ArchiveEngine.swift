import Darwin
import Foundation

struct ArchiveError: LocalizedError {
    let message: String
    let detail: String?
    let passwordRequired: Bool

    /// Сохраняет пользовательское сообщение, подробности и признак необходимости пароля.
    init(_ message: String, detail: String? = nil, passwordRequired: Bool = false) {
        self.message = message
        self.detail = detail
        self.passwordRequired = passwordRequired
    }

    var errorDescription: String? { message }
}

enum ArchiveFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case sevenZip = "7z"
    case zip, tar, gzip = "gz", bzip2 = "bz2", xz, wim

    var id: String { rawValue }
    var engineName: String {
        switch self {
        case .gzip: "gzip"
        case .bzip2: "bzip2"
        default: rawValue
        }
    }
    var singleFile: Bool { [.gzip, .bzip2, .xz].contains(self) }
    var supportsEncryption: Bool { self == .sevenZip || self == .zip }
}

enum Compression: Int, CaseIterable, Identifiable, Codable, Sendable {
    case store = 0, fastest = 1, fast = 3, normal = 5, maximum = 7, ultra = 9

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .store: "Без сжатия"
        case .fastest: "Скоростное"
        case .fast: "Быстрое"
        case .normal: "Обычное"
        case .maximum: "Максимальное"
        case .ultra: "Ультра"
        }
    }
}

enum ConflictPolicy: String, CaseIterable, Identifiable, Codable, Sendable {
    case skip, rename, replace, ask, renameExisting

    var id: String { rawValue }
    var title: String {
        switch self {
        case .skip: "Пропускать"
        case .rename: "Сохранять обе версии"
        case .replace: "Заменять"
        case .ask: "Спрашивать"
        case .renameExisting: "Переименовывать существующий"
        }
    }
}

struct ArchiveEntry: Sendable {
    let path: String
    let rawPath: String
    let isDirectory: Bool
    let size: Int64?
    let packedSize: Int64?
    let modified: String?
    let attributes: String?
    let crc: String?
    let method: String?
    let encrypted: Bool
    let isLink: Bool
    var comment: String?
}

struct ArchiveListing: Sendable {
    let archive: URL
    let properties: [String: String]
    let entries: [ArchiveEntry]
    let headersEncrypted: Bool

    var type: String { properties["Type"] ?? archive.pathExtension }
    var canModify: Bool {
        ["7z", "zip", "tar", "wim"].contains(type.lowercased())
            && (properties["Volumes"].flatMap(Int.init) ?? 1) <= 1 && properties["Offset"] == nil
            && (properties["Images"].flatMap(Int.init) ?? 1) <= 1
            && !ArchiveEngine.isVolume(archive)
    }
    var encrypted: Bool { headersEncrypted || entries.contains(where: \.encrypted) }
}

struct ArchivePreview: Sendable {
    let data: Data
    let isTruncated: Bool
}

final class OperationControl: @unchecked Sendable {
    let settings: ArchiveSettings
    let progress: ArchiveProgress?
    private let resolveConflict: (@Sendable (URL) throws -> ConflictPolicy)?
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false
    private var paused = false

    /// Связывает процесс 7‑Zip с настройками, прогрессом и обработчиком файловых конфликтов.
    init(settings: ArchiveSettings = ArchiveSettings(), progress: ArchiveProgress? = nil,
         resolveConflict: (@Sendable (URL) throws -> ConflictPolicy)? = nil) {
        self.settings = settings
        self.progress = progress
        self.resolveConflict = resolveConflict
    }

    /// Запускает процесс под блокировкой, если операция ещё активна.
    func start(_ process: Process) throws {
        lock.lock()
        defer { lock.unlock() }
        guard !cancelled else { throw CancellationError() }
        try process.run()
        self.process = process
    }

    /// Освобождает ссылку на завершённый процесс и сбрасывает его состояние паузы.
    func finish() {
        lock.lock()
        process = nil
        paused = false
        lock.unlock()
    }

    /// Помечает операцию отменённой и завершает процесс, возобновляя его при необходимости.
    func cancel() {
        progress?.cancel()
        lock.lock()
        cancelled = true
        if let process, process.isRunning {
            process.terminate()
            if paused { _ = kill(process.processIdentifier, SIGCONT) }
        }
        lock.unlock()
    }

    /// Приостанавливает или продолжает текущий процесс и передаёт состояние в окно прогресса.
    func togglePause() {
        lock.withLock {
            guard !cancelled, let process, process.isRunning else { return }
            if kill(process.processIdentifier, paused ? SIGCONT : SIGSTOP) == 0 {
                paused.toggle()
                progress?.setPaused(paused)
            }
        }
    }

    /// Сообщает об отмене операции между шагами, выполняемыми вне процесса 7‑Zip.
    func check() throws {
        lock.lock()
        defer { lock.unlock() }
        if cancelled { throw CancellationError() }
    }

    /// Запрашивает решение для конфликтующего пути назначения.
    func conflict(at url: URL) throws -> ConflictPolicy {
        guard let resolveConflict else { throw ArchiveError("Требуется решение при совпадении имён.", detail: url.path) }
        try check()
        return try resolveConflict(url)
    }
}

enum ArchiveEngine {
    static let manager = FileManager.default
    private static let workspace = projectFolder(for: Bundle.main.bundleURL,
                                                 workingDirectory: URL(filePath: manager.currentDirectoryPath))
    static let initialFolder = workspace ?? manager.homeDirectoryForCurrentUser
    static let temporaryRoot = workFolder(for: workspace, applicationSupport: manager.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support", isDirectory: true))

    /// Определяет корень рабочей копии по расположению пакета или рабочему каталогу тестов.
    static func projectFolder(for bundle: URL, workingDirectory: URL) -> URL? {
        guard bundle.pathExtension == "app" else { return workingDirectory }
        let folder = bundle.deletingLastPathComponent()
        let bin = folder.deletingLastPathComponent()
        let out = bin.deletingLastPathComponent()
        if folder.lastPathComponent.hasPrefix("macos-"), bin.lastPathComponent == "bin", out.lastPathComponent == "out" {
            return out.deletingLastPathComponent()
        }
        let projectFiles = ["build.sh", "Package.swift"]
        return projectFiles.allSatisfy { manager.fileExists(atPath: folder.appendingPathComponent($0).path) } ? folder : nil
    }

    /// Возвращает каталог данных проекта или установленного приложения.
    static func workFolder(for project: URL?, applicationSupport: URL) -> URL {
        project?.appendingPathComponent(".tmp/archive-work", isDirectory: true)
            ?? applicationSupport.appendingPathComponent("local.arc7z.filemanager", isDirectory: true)
    }

    private static let automaticExecutable: URL? = {
        let environment = ProcessInfo.processInfo.environment
        let path = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let folders = path + ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", "/usr/bin"]
        let bundled = Bundle.main.url(forResource: "7zz", withExtension: nil)?.path
        let candidates = [environment["SEVEN_ZIP_BINARY"], bundled].compactMap { $0 }
            + ["7zz", "7z", "7za"].flatMap { name in folders.map { "\($0)/\(name)" } }
        return candidates.lazy.compactMap(executableAtPath).first
    }()

    /// Выбирает исполняемый файл 7‑Zip из настроек или результатов автоматического поиска.
    static func executable(for settings: ArchiveSettings) -> URL? {
        let path = settings.customExecutable
        return path.isEmpty ? automaticExecutable : executableAtPath(path)
    }

    /// Принимает абсолютный путь к исполняемому обычному файлу.
    private static func executableAtPath(_ path: String) -> URL? {
        var isDirectory: ObjCBool = false
        guard path.hasPrefix("/"), manager.fileExists(atPath: path, isDirectory: &isDirectory),
              !isDirectory.boolValue, manager.isExecutableFile(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }

    /// Распознаёт пронумерованные тома 7z, ZIP и RAR по окончанию имени.
    static func isVolume(_ url: URL) -> Bool {
        url.lastPathComponent.lowercased().range(of: #"\.(7z|zip|rar)\.\d+$"#, options: .regularExpression) != nil
    }

    /// Определяет по расширению, следует ли предложить открытие файла как архива.
    static func isArchive(_ url: URL) -> Bool {
        let extensions: Set<String> = [
            "7z", "zip", "rar", "tar", "gz", "gzip", "bz2", "xz", "zst", "tgz", "tbz", "tbz2",
            "txz", "cab", "iso", "lzma", "lzh", "wim", "swm", "ar", "deb", "rpm", "cpio", "jar",
            "apk", "xar", "dmg", "001", "z", "lz", "vhd", "vhdx", "vmdk", "ntfs",
            "zipx", "arj", "chm", "msi", "nsis", "qcow2", "vdi", "apfs", "hfs", "ext", "squashfs", "udf"
        ]
        return extensions.contains(url.pathExtension.lowercased()) || isVolume(url)
    }

    /// Проверяет длину пароля в UTF‑8 и допустимость его передачи через стандартный ввод.
    static func validatePassword(_ password: String) -> Bool {
        password.utf8.count <= 256 && !password.contains(where: { $0.isNewline || $0 == "\0" })
    }

    /// Проверяет ограничение 7‑Zip на длину и печатные ASCII-символы пароля для ZIP.
    static func validateZIPPassword(_ password: String) -> Bool {
        password.utf8.count <= 99 && password.utf8.allSatisfy { (32...126).contains($0) }
    }

    /// Читает технический вывод 7‑Zip и возвращает индекс архива с метаданными и записями.
    static func read(_ url: URL, password: String?, headersEncrypted: Bool = false,
                     control: OperationControl) throws -> ArchiveListing {
        let output = try run(.list, flags: [], archive: url, password: password, control: control)
        let sections = output.components(separatedBy: "\n----------\n")
        let headers = sections[0].components(separatedBy: "\n--\n")
        var properties = fields(headers.last ?? "")
        if let split = headers.dropLast().map(fields).first(where: { $0["Type"] == "Split" }) {
            properties["Volumes"] = split["Volumes"]
        }
        guard properties["Type"] != nil else {
            throw ArchiveError("Не удалось прочитать заголовок архива.", detail: output)
        }
        let anonymousStream = ["gzip", "bzip2", "xz", "lzma", "zstd"].contains(properties["Type"]?.lowercased() ?? "")
        let streamName = URL(fileURLWithPath: properties["Path"] ?? url.lastPathComponent)
            .deletingPathExtension().lastPathComponent
        let entries = sections.dropFirst().joined(separator: "\n----------\n")
            .components(separatedBy: "\n\n").compactMap { block -> ArchiveEntry? in
                let values = fields(block)
                let rawPath = values["Path"] ?? ""
                guard !rawPath.isEmpty || anonymousStream && values["Size"] != nil else { return nil }
                var path = (rawPath.isEmpty ? streamName : rawPath)[...]
                while path.hasPrefix("./") { path = path.dropFirst(2) }
                let attributes = values["Attributes"] ?? ""
                let isDirectory = values["Folder"] == "+" || attributes.hasPrefix("D")
                    || attributes.split(separator: " ").contains(where: { $0.hasPrefix("drwx") })
                if isDirectory && (path.isEmpty || path == ".") { return nil }
                let isLink = values["Symbolic Link"]?.isEmpty == false || values["Hard Link"]?.isEmpty == false
                    || attributes.split(separator: " ").contains(where: { $0.hasPrefix("lrwx") })
                return ArchiveEntry(
                    path: String(path), rawPath: rawPath, isDirectory: isDirectory, size: values["Size"].flatMap(Int64.init),
                    packedSize: values["Packed Size"].flatMap(Int64.init),
                    modified: values["Modified"], attributes: attributes.isEmpty ? nil : attributes,
                    crc: values["CRC"], method: values["Method"], encrypted: values["Encrypted"] == "+",
                    isLink: isLink, comment: values["Comment"]
                )
            }
        return ArchiveListing(archive: url, properties: properties, entries: entries,
                              headersEncrypted: headersEncrypted)
    }

    /// Разбирает пары ключей и значений технического вывода, сохраняя первое значение ключа.
    private static func fields(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let separator = line.range(of: " = ") else { continue }
            let key = String(line[..<separator.lowerBound])
            if result[key] == nil { result[key] = String(line[separator.upperBound...]) }
        }
        return result
    }

    /// Создаёт архив во временном каталоге и публикует итоговый файл или набор томов.
    static func create(source: URL, names: [String], output: URL, options: ArchiveCreationOptions,
                       password: String, control: OperationControl) throws -> URL {
        guard !names.isEmpty else { throw ArchiveError("Выберите файлы для архива.") }
        guard password.isEmpty || options.format.supportsEncryption &&
                validatePassword(password) && (options.format != .zip || validateZIPPassword(password)) else {
            throw ArchiveError("Пароль содержит символы, которые не поддерживает выбранный формат.")
        }
        try checkSources(source, names: names, archive: output)
        if options.format.singleFile {
            let value = try names.first.map { try source.appendingPathComponent($0).resourceValues(forKeys: [.isRegularFileKey]) }
            guard names.count == 1, value?.isRegularFile == true else {
                throw ArchiveError("Для этого формата выберите один обычный файл.")
            }
        }
        try requireAvailable(output)
        if !options.volumes.isEmpty {
            // Leftover parts can make 7-Zip treat unrelated data as part of the new archive.
            let folder = output.deletingLastPathComponent()
            if let existing = try directoryContents(folder).first(where: { volumeNumber($0, of: output) != nil }) {
                try requireAvailable(existing)
            }
        }

        let flags = try options.arguments(hasPassword: !password.isEmpty)
        let result = try withJob { job in
            let staged = job.appendingPathComponent("result.\(options.format.rawValue)")
            let input = options.flatten ? try flattenedSource(source, names: names, in: job, control: control) : (source, names)
            try run(.add, flags: flags, archive: staged, items: input.1, directory: input.0,
                    password: password, control: control)
            try control.check()
            control.progress?.begin(.savingArchive, file: output.lastPathComponent)
            guard !options.volumes.isEmpty else {
                if options.selfExtracting {
                    let wrapper = job.appendingPathComponent("result.command")
                    try FileUtilities.selfExtractor(from: staged, to: wrapper, control: control)
                    try control.check()
                    try manager.moveItem(at: wrapper, to: output)
                } else {
                    try manager.moveItem(at: staged, to: output)
                }
                return output
            }
            return try publishVolumes(staged: staged, output: output, control: control)
        }
        if options.trashSources {
            do {
                for name in names { try manager.trashItem(at: source.appendingPathComponent(name), resultingItemURL: nil) }
            } catch {
                throw ArchiveError("Архив создан. Перенос исходников в Корзину завершился с ошибкой.",
                                   detail: result.path + "\n" + error.localizedDescription)
            }
        }
        return result
    }

    /// Собирает дерево исходников в один уровень и проверяет уникальность конечных имён.
    private static func flattenedSource(_ source: URL, names: [String], in job: URL,
                                        control: OperationControl) throws -> (URL, [String]) {
        let folder = job.appendingPathComponent("flat", isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        var files: [String] = []
        /// Рекурсивно копирует файлы выбранного объекта в плоский промежуточный каталог.
        func collect(_ file: URL) throws {
            try control.check()
            let values = try file.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if values.isDirectory == true && values.isSymbolicLink != true {
                for child in try directoryContents(file).sorted(by: { $0.path < $1.path }) { try collect(child) }
            } else {
                let target = folder.appendingPathComponent(file.lastPathComponent)
                try requireAvailable(target)
                try manager.copyItem(at: file, to: target)
                files.append(file.lastPathComponent)
            }
        }
        for name in names { try collect(source.appendingPathComponent(name)) }
        guard !files.isEmpty else { throw ArchiveError("В выборе нет файлов для плоского архива.") }
        return (folder, files)
    }

    /// Извлекает номер тома из имени файла с нужным базовым именем.
    private static func volumeNumber(_ file: URL, of archive: URL) -> Int? {
        guard file.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(archive.lastPathComponent)
            == .orderedSame else { return nil }
        let suffix = file.pathExtension
        guard suffix.count >= 3, suffix.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return Int(suffix)
    }

    /// Сообщает о конфликте, когда имя назначения уже занимает файл, папка или ссылка.
    static func requireAvailable(_ output: URL) throws {
        if itemExists(output) {
            throw ArchiveError("В папке назначения уже есть файл с таким именем.", detail: output.path)
        }
    }

    /// Проверяет непрерывность нумерации и публикует тома, возвращая путь к первому.
    private static func publishVolumes(staged: URL, output: URL, control: OperationControl) throws -> URL {
        let volumes = try directoryContents(staged.deletingLastPathComponent()).compactMap { file in
            volumeNumber(file, of: staged).map { (number: $0, file: file) }
        }.sorted { $0.number < $1.number }
        guard !volumes.isEmpty, volumes.enumerated().allSatisfy({ $0.offset + 1 == $0.element.number }) else {
            throw ArchiveError("7‑Zip не создал полный набор томов.")
        }
        let targets = volumes.reversed().map { volume in
            (source: volume.file, destination: output.appendingPathExtension(volume.file.pathExtension))
        }
        try publish(targets.map { ($0.source, $0.destination) }, control: control)
        return output.appendingPathExtension("001")
    }

    /// Перемещает подготовленные файлы по назначению и удаляет результаты этого переноса при ошибке.
    static func publish(_ targets: [(URL, URL)], control: OperationControl) throws {
        for (_, target) in targets { try requireAvailable(target) }
        var published: [URL] = []
        do {
            for (source, target) in targets {
                try control.check()
                control.progress?.setFile(target.lastPathComponent)
                try manager.moveItem(at: source, to: target)
                published.append(target)
            }
        } catch {
            for file in published.reversed() { try? manager.removeItem(at: file) }
            throw error
        }
    }

    /// Добавляет или синхронизирует выбранные исходники в указанной папке архива.
    static func add(source: URL, names: [String], listing: ArchiveListing, prefix: String,
                    password: String?, mode: ArchiveUpdateMode = .add, control: OperationControl) throws -> ArchiveListing {
        guard !names.isEmpty else { throw ArchiveError("Выберите файлы для архива.") }
        try checkSources(source, names: names, archive: listing.archive)
        if listing.encrypted { try test(listing.archive, password: password, control: control) }
        return try withJob { job in
            var flags = ["-sse", "-snl"] + mode.arguments
            if listing.headersEncrypted { flags.append("-mhe=on") }
            if listing.encrypted && listing.type == "zip" {
                let usesAES = listing.entries.contains { $0.encrypted && $0.method?.contains("AES") == true }
                flags.append("-mem=\(usesAES ? "AES256" : "ZipCrypto")")
            }
            if listing.encrypted && !listing.headersEncrypted { flags.append("-p") }

            let input: URL
            let targets: [String]
            if prefix.isEmpty && mode != .synchronize {
                input = source
                targets = names
            } else {
                if !prefix.isEmpty { try validatePath(prefix) }
                input = job.appendingPathComponent("input", isDirectory: true)
                let folder = prefix.isEmpty ? input : input.appendingPathComponent(prefix, isDirectory: true)
                try manager.createDirectory(at: folder, withIntermediateDirectories: true)
                for name in names {
                    try control.check()
                    let target = folder.appendingPathComponent(name)
                    try manager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try manager.copyItem(at: source.appendingPathComponent(name), to: target)
                }
                targets = mode == .synchronize ? [prefix.isEmpty ? "." : prefix] : names.map { "\(prefix)/\($0)" }
            }
            return try update(.add, listing: listing, flags: flags, names: targets,
                              directory: input, password: password, job: job, control: control)
        }
    }

    /// Применяет команду изменения к проверенным путям внутри архива.
    static func change(_ command: SevenZipCommand, listing: ArchiveListing, names: [String],
                       password: String?, control: OperationControl) throws -> ArchiveListing {
        for name in names { try validatePath(name) }
        return try withJob { job in
            let flags = listing.headersEncrypted ? ["-mhe=on"] : []
            return try update(command, listing: listing, flags: flags, names: names, directory: nil,
                              password: password, job: job, control: control)
        }
    }

    /// Перепроверяет возможность изменения непосредственно перед запуском 7‑Zip.
    private static func update(_ command: SevenZipCommand, listing: ArchiveListing, flags: [String],
                               names: [String], directory: URL?, password: String?, job: URL,
                               control: OperationControl) throws -> ArchiveListing {
        guard listing.canModify else { throw ArchiveError("Этот архив открыт только для чтения.") }
        let current = try read(listing.archive, password: password, control: control)
        guard current.canModify else { throw ArchiveError("Этот архив открыт только для чтения.") }
        try run(command, flags: flags + ["-y", "-w\(job.path)"], archive: listing.archive,
                items: names, directory: directory, password: password, control: control)
        return try read(listing.archive, password: password, headersEncrypted: listing.headersEncrypted,
                        control: control)
    }

    /// Запускает проверку целостности архива без экспорта его содержимого.
    static func test(_ archive: URL, password: String?, control: OperationControl) throws {
        try run(.test, flags: [], archive: archive, password: password, control: control)
    }

    /// Распаковывает выбранные записи в промежуточный каталог и переносит их по назначению.
    static func extract(_ listing: ArchiveListing, paths: [String], to destination: URL,
                        policy: ConflictPolicy, pathMode: ArchivePathMode = .full, eliminateRoot: Bool = false,
                        restoreLinks: Bool = false,
                        password: String?, control: OperationControl) throws -> Int {
        try withJob { job in
            let staging = job.appendingPathComponent("extracted", isDirectory: true)
            let links = restoreLinks && pathMode == .full
            try unpack(listing, paths: paths, to: staging, password: password, allowLinks: links, control: control)
            control.progress?.begin(.savingFiles)
            let realDestination = destination.resolvingSymlinksInPath()
            _ = try directoryContents(realDestination)
            let items = try directoryContents(staging)
            if eliminateRoot, items.count == 1, let root = items.first,
               root.lastPathComponent == destination.lastPathComponent,
               try root.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
                // Use the selected root's children as the output hierarchy.
                return try publishExtraction(root: root, destination: realDestination, job: job,
                                             policy: policy, pathMode: pathMode, links: links, control: control)
            }
            return try publishExtraction(root: staging, destination: realDestination, job: job,
                                         policy: policy, pathMode: pathMode, links: links, control: control)
        }
    }

    /// Переносит проверенные файлы, затем восстанавливает допустимые символические ссылки.
    private static func publishExtraction(root: URL, destination: URL, job: URL, policy: ConflictPolicy,
                                          pathMode: ArchivePathMode, links: Bool, control: OperationControl) throws -> Int {
        let pending = links ? try detachLinks(in: root, job: job, control: control) : []
        try validateTree(root, control: control)
        var count = try directoryContents(root).sorted(by: { $0.path < $1.path }).reduce(0) { count, item in
            count + (try place(item, in: destination, policy: policy, flatten: pathMode == .flat,
                              move: links, control: control))
        }
        for link in pending {
            try control.check()
            let parent = destination.appendingPathComponent(link.relative).deletingLastPathComponent()
            try validateLink(link.target, in: parent, root: destination)
            if contained(parent, in: destination), parent.resolvingSymlinksInPath().path == parent.standardizedFileURL.path {
                count += try place(link.staged, in: parent, policy: policy, move: true, control: control)
            } else {
                throw ArchiveError("Путь ссылки выходит за пределы папки назначения.", detail: link.relative)
            }
        }
        return count
    }

    private struct PendingLink {
        let staged: URL
        let relative: String
        let target: String
    }

    /// Отделяет проверенные символические ссылки и запоминает их относительные пути для переноса.
    private static func detachLinks(in root: URL, job: URL, control: OperationControl) throws -> [PendingLink] {
        let values: [URLResourceKey] = [.isSymbolicLinkKey, .isDirectoryKey]
        guard let items = manager.enumerator(at: root, includingPropertiesForKeys: values) else { return [] }
        var pending: [(file: URL, relative: String, target: String)] = []
        for case let file as URL in items {
            try control.check()
            guard try file.resourceValues(forKeys: Set(values)).isSymbolicLink == true else { continue }
            items.skipDescendants()
            let target = try manager.destinationOfSymbolicLink(atPath: file.path)
            try validateLink(target, in: file.deletingLastPathComponent(), root: root)
            let relative = String(file.path.dropFirst(root.path.count + 1))
            pending.append((file, relative, target))
        }
        return try pending.sorted { $0.relative < $1.relative }.enumerated().map { index, link in
            let folder = job.appendingPathComponent("link-\(index)", isDirectory: true)
            try manager.createDirectory(at: folder, withIntermediateDirectories: false)
            let staged = folder.appendingPathComponent(link.file.lastPathComponent)
            try manager.moveItem(at: link.file, to: staged)
            return PendingLink(staged: staged, relative: link.relative, target: link.target)
        }
    }

    /// Проверяет, что нормализованный путь находится в заданном каталоге или совпадает с ним.
    private static func contained(_ file: URL, in root: URL) -> Bool {
        let base = root.standardizedFileURL.path
        let path = file.standardizedFileURL.path
        return path == base || path.hasPrefix(base.hasSuffix("/") ? base : base + "/")
    }

    /// Проверяет, что относительная ссылка ведёт на существующий объект внутри целевого каталога.
    private static func validateLink(_ target: String, in folder: URL, root: URL) throws {
        let path = folder.appendingPathComponent(target).standardizedFileURL
        guard !target.hasPrefix("/"), contained(path, in: root),
              path.resolvingSymlinksInPath().path == path.path,
              manager.fileExists(atPath: path.path) else {
            throw ArchiveError("Можно восстановить только относительную ссылку на существующий объект внутри папки.",
                               detail: target)
        }
    }

    /// Извлекает одну обычную запись во временный рабочий каталог для редактора или вложенного архива.
    static func materialize(_ listing: ArchiveListing, path: String, password: String?,
                            control: OperationControl) throws -> URL {
        try validatePath(path)
        let work = try makeJob()
        do {
            try unpack(listing, paths: [path], to: work, password: password, control: control)
            try validateTree(work, control: control)
            let output = work.appendingPathComponent(path)
            guard try output.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                throw ArchiveError("Выбранный файл не извлечён.", detail: path)
            }
            return output
        } catch {
            try? manager.removeItem(at: work)
            throw error
        }
    }

    /// Находит принадлежащий приложению временный каталог операции, содержащий указанный файл.
    static func jobFolder(containing url: URL) -> URL? {
        var parent = url.deletingLastPathComponent()
        while parent.path.hasPrefix(temporaryRoot.path + "/") {
            if parent.deletingLastPathComponent().path == temporaryRoot.path,
               parent.lastPathComponent.hasPrefix("job-") { return parent }
            parent = parent.deletingLastPathComponent()
        }
        return nil
    }

    /// Удаляет старые временные каталоги операций, которые не используются текущим сеансом.
    static func clearOldJobs(excluding protected: Set<URL>, control: OperationControl) throws -> Int {
        guard itemExists(temporaryRoot) else { return 0 }
        var count = 0
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        for job in try directoryContents(temporaryRoot) where job.lastPathComponent.hasPrefix("job-") && !protected.contains(job) {
            try control.check()
            guard UUID(uuidString: String(job.lastPathComponent.dropFirst(4))) != nil else { continue }
            let values = try job.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey])
            if values.isDirectory == true, values.isSymbolicLink != true,
               let modified = values.contentModificationDate, modified < cutoff {
                try manager.removeItem(at: job)
                count += 1
            }
        }
        return count
    }

    /// Вычисляет выбранную контрольную сумму через 7‑Zip и возвращает текстовый отчёт.
    static func hash(source: URL, names: [String], method: HashMethod, control: OperationControl) throws -> String {
        try run(.hash, flags: ["-scrc" + method.rawValue], archive: nil, items: names, directory: source,
                password: nil, control: control)
    }

    /// Запускает встроенный тест производительности 7‑Zip и возвращает отчёт движка.
    static func benchmark(control: OperationControl) throws -> String {
        try run(.benchmark, flags: ["-md21"], archive: nil, items: ["1"], password: nil, control: control)
    }
    /// Читает ограниченный объём байтов одной файловой записи прямо из потока 7‑Zip.
    static func preview(_ archive: URL, path: String, password: String?,
                        limit: Int = 16 * 1024 * 1024, control: OperationControl) throws -> ArchivePreview {
        precondition(limit > 0)
        try validatePath(path)
        let current = try read(archive, password: password, control: control)
        let matches = current.entries.filter { $0.path == path }
        guard matches.count == 1, let entry = matches.first, !entry.isDirectory, !entry.isLink else {
            throw ArchiveError("Не удалось выбрать один файл для просмотра.", detail: path)
        }
        let preview = try execute(.preview, flags: [], archive: archive, items: entry.rawPath.isEmpty ? [] : [entry.rawPath],
                                  directory: nil, password: password, limit: limit, control: control)
        if !preview.isTruncated, let size = entry.size, preview.data.count != size {
            throw ArchiveError("Размер полученных данных отличается от размера файла в архиве.", detail: path)
        }
        return preview
    }

    /// Проверяет выбранные записи и распаковывает их в промежуточную папку.
    private static func unpack(_ listing: ArchiveListing, paths: [String], to destination: URL,
                               password: String?, allowLinks: Bool = false, control: OperationControl) throws {
        let selected = try Set(paths.map { path in
            try validatePath(path)
            return path
        })
        let current = try read(listing.archive, password: password, control: control)
        let entries = current.entries.filter { item in
            selected.isEmpty || selected.contains(item.path) || item.path.split(separator: "/")
                .dropLast().reduce(into: ("", false)) { state, component in
                    state.0 += state.0.isEmpty ? String(component) : "/\(component)"
                    state.1 = state.1 || selected.contains(state.0)
                }.1
        }
        for entry in entries {
            try validatePath(entry.path)
            if entry.isLink && !allowLinks { throw ArchiveError("В выборе есть ссылка внутри архива.", detail: entry.path) }
        }
        if let progress = control.progress {
            let files = entries.filter { !$0.isDirectory }
            let sizes = files.compactMap(\.size)
            if sizes.count == files.count {
                progress.setTotal(sizes.reduce(0.0) { $0 + Double($1) })
            }
        }
        if !selected.isEmpty && entries.isEmpty {
            throw ArchiveError("Выбранные файлы больше не найдены в архиве.")
        }
        let archivePaths = Set(paths.flatMap { path in
            entries.compactMap { entry -> String? in
                guard !entry.rawPath.isEmpty, entry.path == path || entry.path.hasPrefix(path + "/") else { return nil }
                let rawPrefix = entry.rawPath.dropLast(entry.path.count)
                return rawPrefix + path
            }
        })
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        try run(.extract, flags: ["-y", "-aou", "-o\(destination.path)"], archive: listing.archive,
                items: archivePaths.sorted(), password: password, control: control)
    }

    /// Отклоняет опасные компоненты пути перед передачей записи движку.
    private static func validatePath(_ path: String) throws {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.contains("\\"), !path.contains(where: { $0.isNewline || $0 == "\0" }),
              !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }),
              !(parts.first?.contains(":") ?? false) else {
            throw ArchiveError("Небезопасный или неподдерживаемый путь внутри архива.", detail: path)
        }
    }

    /// Проверяет дерево распаковки и допускает к переносу обычные файлы и папки.
    private static func validateTree(_ root: URL, control: OperationControl) throws {
        for url in try directoryContents(root) {
            try control.check()
            let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey])
            guard values.isSymbolicLink != true,
                  values.isRegularFile == true || values.isDirectory == true else {
                throw ArchiveError("Этот тип объекта нельзя извлечь.", detail: url.lastPathComponent)
            }
            if values.isDirectory == true { try validateTree(url, control: control) }
        }
    }

    /// Читает элементы папки с типом объекта и признаком символической ссылки.
    private static func directoryContents(_ url: URL) throws -> [URL] {
        try manager.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    }

    /// Копирует или переносит объект, применяя плоский режим и выбранное правило конфликтов.
    static func place(_ item: URL, in folder: URL, policy: ConflictPolicy,
                      flatten: Bool = false, move: Bool = false, control: OperationControl) throws -> Int {
        try control.check()
        control.progress?.setFile(item.lastPathComponent)
        let target = folder.appendingPathComponent(item.lastPathComponent)
        let values = try item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        let itemIsFolder = values.isDirectory == true && values.isSymbolicLink != true
        if flatten && itemIsFolder {
            return try directoryContents(item).sorted(by: { $0.path < $1.path }).reduce(0) {
                $0 + (try place($1, in: folder, policy: policy, flatten: true, control: control))
            }
        }
        if !itemExists(target) {
            try transferFile(item, to: target, move: move)
            return 1
        }
        let targetValues = try target.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        if itemIsFolder && targetValues.isDirectory == true && targetValues.isSymbolicLink != true {
            var copied = 0
            for child in try directoryContents(item) {
                copied += try place(child, in: target, policy: policy, move: move, control: control)
            }
            if move {
                if try directoryContents(item).isEmpty { try manager.removeItem(at: item) }
            }
            return copied
        }
        let decision = try policy == .ask ? control.conflict(at: target) : policy
        switch decision {
        case .skip:
            return 0
        case .rename:
            try transferFile(item, to: uniqueName(target, isFolder: itemIsFolder), move: move)
            return 1
        case .renameExisting:
            let backup = uniqueName(target, isFolder: targetValues.isDirectory == true)
            try manager.moveItem(at: target, to: backup)
            do { try transferFile(item, to: target, move: move) }
            catch {
                if !itemExists(target) { try manager.moveItem(at: backup, to: target) }
                throw error
            }
            return 1
        case .replace:
            var recovered: NSURL?
            try manager.trashItem(at: target, resultingItemURL: &recovered)
            do { try transferFile(item, to: target, move: move) }
            catch {
                if let recovered, !itemExists(target) { try manager.moveItem(at: recovered as URL, to: target) }
                throw error
            }
            return 1
        case .ask:
            throw ArchiveError("Выберите действие при совпадении имён.")
        }
    }

    /// Выполняет перенос или копирование одного объекта в указанный путь.
    private static func transferFile(_ source: URL, to destination: URL, move: Bool) throws {
        if move { try manager.moveItem(at: source, to: destination) }
        else { try manager.copyItem(at: source, to: destination) }
    }

    /// Находит свободное имя с числовым суффиксом, сохраняя расширение файла.
    private static func uniqueName(_ file: URL, isFolder: Bool) -> URL {
        let suffix = isFolder || file.pathExtension.isEmpty ? "" : "." + file.pathExtension
        let stem = suffix.isEmpty ? file.lastPathComponent : file.deletingPathExtension().lastPathComponent
        let parent = file.deletingLastPathComponent()
        var number = 2
        while true {
            let candidate = parent.appendingPathComponent("\(stem) (\(number))\(suffix)")
            if !itemExists(candidate) { return candidate }
            number += 1
        }
    }

    /// Проверяет наличие объекта, в том числе символической ссылки на отсутствующую цель.
    static func itemExists(_ url: URL) -> Bool {
        manager.fileExists(atPath: url.path) || (try? manager.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    /// Проверяет, что архив назначения не входит в набор исходников.
    static func checkSources(_ source: URL, names: [String], archive: URL) throws {
        let archivePath = archive.resolvingSymlinksInPath().path
        for name in names {
            let input = source.appendingPathComponent(name).resolvingSymlinksInPath().path
            if archivePath == input || archivePath.hasPrefix(input + "/") {
                throw ArchiveError("Архив нельзя добавить в самого себя.", detail: name)
            }
        }
    }

    /// Создаёт отдельный каталог операции со случайным идентификатором.
    private static func makeJob() throws -> URL {
        let job = temporaryRoot.appendingPathComponent("job-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: job, withIntermediateDirectories: true)
        return job
    }

    /// Выполняет блок в каталоге операции и убирает его по завершении блока.
    static func withJob<T>(_ operation: (URL) throws -> T) throws -> T {
        let job = try makeJob()
        defer { try? manager.removeItem(at: job) }
        return try operation(job)
    }

    /// Запускает 7‑Zip и декодирует полный текстовый вывод в UTF‑8.
    @discardableResult
    private static func run(_ command: SevenZipCommand, flags: [String], archive: URL?, items: [String] = [],
                            directory: URL? = nil, password: String?, control: OperationControl) throws -> String {
        let result = try execute(command, flags: flags, archive: archive, items: items, directory: directory,
                                 password: password, limit: nil, control: control)
        return String(decoding: result.data, as: UTF8.self)
    }

    /// Запускает процесс 7‑Zip, обслуживает ввод, диагностику и предел чтения бинарного вывода.
    private static func execute(_ command: SevenZipCommand, flags: [String], archive: URL?, items: [String],
                                directory: URL?, password: String?, limit: Int?,
                                control: OperationControl) throws -> ArchivePreview {
        guard let executable = executable(for: control.settings) else {
            if !control.settings.customExecutable.isEmpty {
                throw ArchiveError("Выбранный движок 7‑Zip недоступен.", detail: control.settings.customExecutable)
            }
            throw ArchiveError("Не найден движок 7‑Zip.",
                               detail: "Укажите путь к движку в настройках или установите его командой brew install sevenzip.")
        }
        let task = Process()
        task.executableURL = executable
        task.currentDirectoryURL = directory
        let progress = (command == .add || command == .extract) ? control.progress : nil
        var options = try control.settings.options(for: command)
        if flags.contains(where: { $0.hasPrefix("-mmt") }) { options.removeAll { $0.hasPrefix("-mmt") } }
        if progress != nil {
            options.removeAll { $0 == "-bb0" }
            if !options.contains(where: { $0.hasPrefix("-bb") }) { options.append("-bb1") }
        }
        let console = progress == nil ? "-bd" : "-bsp1"
        task.arguments = [command.verb, console, "-sccUTF-8", "-spd", "-ssc"] + command.fixedOptions
            + options + flags + ["--"] + (archive.map { [$0.path] } ?? []) + items
        let output = Pipe()
        let diagnostics = limit == nil ? output : Pipe()
        task.standardOutput = output
        task.standardError = diagnostics
        let input = Pipe()
        task.standardInput = input
        try control.start(task)
        defer {
            if task.isRunning { task.terminate() }
            control.finish()
        }
        let log = limit.map { _ in CommandDiagnostics(diagnostics.fileHandleForReading) }
        try input.fileHandleForReading.close()
        if let password, !password.isEmpty {
            let responses = String(repeating: password + "\n", count: 4)
            try? input.fileHandleForWriting.write(contentsOf: Data(responses.utf8))
        }
        try input.fileHandleForWriting.close()
        var data = Data()
        var isTruncated = false
        if let limit {
            let reader = output.fileHandleForReading
            defer { try? reader.close() }
            do {
                while let chunk = try reader.read(upToCount: 64 * 1024), !chunk.isEmpty {
                    let remaining = limit - data.count
                    if chunk.count > remaining {
                        data.append(contentsOf: chunk.prefix(remaining))
                        isTruncated = true
                        if task.isRunning { task.terminate() }
                        break
                    }
                    data.append(chunk)
                }
            } catch {
                try control.check()
                throw error
            }
        } else if let progress {
            var reader = SevenZipProgressReader(progress: progress, phase: command == .add ? .compressing : .extracting)
            let handle = output.fileHandleForReading
            while true {
                let chunk = handle.availableData
                if chunk.isEmpty { break }
                reader.consume(chunk)
            }
            data = reader.finish()
        } else {
            data = output.fileHandleForReading.readDataToEndOfFile()
        }
        task.waitUntilExit()
        let diagnosticData = log?.result() ?? data
        try control.check()
        if !isTruncated && task.terminationStatus != 0 {
            let result = String(decoding: diagnosticData, as: UTF8.self)
            let lower = result.lowercased()
            let needsPassword = lower.contains("wrong password")
                || (password?.isEmpty != false && lower.contains("enter password"))
            let message = needsPassword
                ? "Требуется пароль или введён неверный пароль."
                : "Операция 7‑Zip завершилась с ошибкой (код \(task.terminationStatus))."
            throw ArchiveError(message, detail: String(result.suffix(6_000)), passwordRequired: needsPassword)
        }
        return ArchivePreview(data: data, isTruncated: isTruncated)
    }
}

private final class CommandDiagnostics: @unchecked Sendable {
    private let completed = DispatchGroup()
    private var tail = Data()

    /// Запускает чтение диагностического потока параллельно с чтением основных данных.
    init(_ handle: FileHandle) {
        completed.enter()
        DispatchQueue.global(qos: .utility).async {
            defer { self.completed.leave() }
            while let chunk = try? handle.read(upToCount: 4096), !chunk.isEmpty {
                self.tail.append(chunk)
                if self.tail.count > 16_384 { self.tail.removeFirst(self.tail.count - 16_384) }
            }
        }
    }

    /// Дожидается окончания чтения и возвращает накопленную диагностику.
    func result() -> Data {
        completed.wait()
        return tail
    }
}
