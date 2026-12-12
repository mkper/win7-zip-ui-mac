import Arc7zApplication
import Arc7zDomain
import Arc7zLocalization
import Foundation

package final class ArchiveEngine: ArchiveOperations, @unchecked Sendable {
    private let manager: FileManager
    private let workspace: any WorkspaceOperations
    private let files: FileUtilities
    private let configuration: any CommandConfiguration
    private let automaticExecutable: URL?

    /// Настраивает архивный адаптер и разрешает системный путь к движку для текущего запуска.
    package init(workspace: any WorkspaceOperations, files: FileUtilities,
                 configuration: any CommandConfiguration, manager: FileManager = .default,
                 bundle: Bundle = .main, environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.workspace = workspace
        self.files = files
        self.configuration = configuration
        self.manager = manager
        automaticExecutable = Self.findExecutable(in: bundle, environment: environment, manager: manager)
    }

    /// Ищет 7‑Zip по переопределению, ресурсам пакета и каталогам поиска.
    private static func findExecutable(in bundle: Bundle, environment: [String: String], manager: FileManager) -> URL? {
        let path = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let folders = path + ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", "/usr/bin"]
        let bundled = bundle.url(forResource: "7zz", withExtension: nil)?.path
        let candidates = [environment["SEVEN_ZIP_BINARY"], bundled].compactMap { $0 }
            + ["7zz", "7z", "7za"].flatMap { name in folders.map { "\($0)/\(name)" } }
        return candidates.lazy.compactMap { executableAtPath($0, manager: manager) }.first
    }

    /// Выбирает исполняемый файл 7‑Zip из настроек или результатов автоматического поиска.
    package func executable(for settings: ArchiveSettings) -> URL? {
        let path = settings.customExecutable
        return path.isEmpty ? automaticExecutable : Self.executableAtPath(path, manager: manager)
    }

    /// Принимает абсолютный путь к исполняемому обычному файлу.
    private static func executableAtPath(_ path: String, manager: FileManager) -> URL? {
        var isDirectory: ObjCBool = false
        guard path.hasPrefix("/"), manager.fileExists(atPath: path, isDirectory: &isDirectory),
              !isDirectory.boolValue, manager.isExecutableFile(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }

    /// Читает технический вывод 7‑Zip и возвращает индекс архива с метаданными и записями.
    package func read(_ url: URL, password: String?, headersEncrypted: Bool = false,
                     control: OperationControl) throws -> ArchiveListing {
        let output = try run(.list, flags: [], archive: url, password: password, control: control)
        let sections = output.components(separatedBy: "\n----------\n")
        let headers = sections[0].components(separatedBy: "\n--\n")
        var properties = fields(headers.last ?? "")
        if let split = headers.dropLast().map(fields).first(where: { $0["Type"] == "Split" }) {
            properties["Volumes"] = split["Volumes"]
        }
        guard properties["Type"] != nil else {
            throw ArchiveError(L10n.text("engine.couldNotReadTheArchiveHeader"), detail: output)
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
    private func fields(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let separator = line.range(of: " = ") else { continue }
            let key = String(line[..<separator.lowerBound])
            if result[key] == nil { result[key] = String(line[separator.upperBound...]) }
        }
        return result
    }

    /// Создаёт архив во временном каталоге и публикует итоговый файл или набор томов.
    package func create(source: URL, names: [String], output: URL, options: ArchiveCreationOptions,
                       password: String, control: OperationControl) throws -> URL {
        guard !names.isEmpty else { throw ArchiveError(L10n.text("engine.selectFilesToArchive")) }
        guard password.isEmpty || options.format.supportsEncryption &&
                ArchiveNaming.validatePassword(password) && (options.format != .zip || ArchiveNaming.validateZIPPassword(password)) else {
            throw ArchiveError(L10n.text("engine.unsupportedPasswordCharacters"))
        }
        try checkSources(source, names: names, archive: output)
        if options.format.singleFile {
            let value = try names.first.map { try source.appendingPathComponent($0).resourceValues(forKeys: [.isRegularFileKey]) }
            guard names.count == 1, value?.isRegularFile == true else {
                throw ArchiveError(L10n.text("engine.selectOneRegularFileForThisFormat"))
            }
        }
        try files.requireAvailable(output)
        if !options.volumes.isEmpty {
            // Leftover parts can make 7-Zip treat unrelated data as part of the new archive.
            let folder = output.deletingLastPathComponent()
            if let existing = try directoryContents(folder).first(where: { volumeNumber($0, of: output) != nil }) {
                try files.requireAvailable(existing)
            }
        }

        let flags = try options.arguments(hasPassword: !password.isEmpty)
        let result = try workspace.withJob { job in
            let staged = job.appendingPathComponent("result.\(options.format.rawValue)")
            let input = options.flatten ? try flattenedSource(source, names: names, in: job, control: control) : (source, names)
            try run(.add, flags: flags, archive: staged, items: input.1, directory: input.0,
                    password: password, control: control)
            try control.check()
            control.progress?.begin(.savingArchive, file: output.lastPathComponent)
            guard !options.volumes.isEmpty else {
                if options.selfExtracting {
                    let wrapper = job.appendingPathComponent("result.command")
                    try files.selfExtractor(from: staged, to: wrapper, control: control)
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
                throw ArchiveError(L10n.text("engine.couldNotTrashSources"),
                                   detail: result.path + "\n" + error.localizedDescription)
            }
        }
        return result
    }

    /// Собирает дерево исходников в один уровень и проверяет уникальность конечных имён.
    private func flattenedSource(_ source: URL, names: [String], in job: URL,
                                        control: OperationControl) throws -> (URL, [String]) {
        let folder = job.appendingPathComponent("flat", isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        var collected: [String] = []
        /// Рекурсивно копирует файлы выбранного объекта в плоский промежуточный каталог.
        func collect(_ file: URL) throws {
            try control.check()
            let values = try file.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if values.isDirectory == true && values.isSymbolicLink != true {
                for child in try directoryContents(file).sorted(by: { $0.path < $1.path }) { try collect(child) }
            } else {
                let target = folder.appendingPathComponent(file.lastPathComponent)
                try files.requireAvailable(target)
                try manager.copyItem(at: file, to: target)
                collected.append(file.lastPathComponent)
            }
        }
        for name in names { try collect(source.appendingPathComponent(name)) }
        guard !collected.isEmpty else { throw ArchiveError(L10n.text("engine.emptyFlatSource")) }
        return (folder, collected)
    }

    /// Извлекает номер тома из имени файла с нужным базовым именем.
    private func volumeNumber(_ file: URL, of archive: URL) -> Int? {
        guard file.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(archive.lastPathComponent)
            == .orderedSame else { return nil }
        let suffix = file.pathExtension
        guard suffix.count >= 3, suffix.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return Int(suffix)
    }

    /// Проверяет непрерывность нумерации и публикует тома, возвращая путь к первому.
    private func publishVolumes(staged: URL, output: URL, control: OperationControl) throws -> URL {
        let volumes = try directoryContents(staged.deletingLastPathComponent()).compactMap { file in
            volumeNumber(file, of: staged).map { (number: $0, file: file) }
        }.sorted { $0.number < $1.number }
        guard !volumes.isEmpty, volumes.enumerated().allSatisfy({ $0.offset + 1 == $0.element.number }) else {
            throw ArchiveError(L10n.text("engine.zipDidNotCreateTheCompleteSetOfVolumes"))
        }
        let targets = volumes.reversed().map { volume in
            (source: volume.file, destination: output.appendingPathExtension(volume.file.pathExtension))
        }
        try files.publish(targets.map { ($0.source, $0.destination) }, control: control)
        return output.appendingPathExtension("001")
    }

    /// Добавляет или синхронизирует выбранные исходники в указанной папке архива.
    package func add(source: URL, names: [String], listing: ArchiveListing, prefix: String,
                    password: String?, mode: ArchiveUpdateMode = .add, control: OperationControl) throws -> ArchiveListing {
        guard !names.isEmpty else { throw ArchiveError(L10n.text("engine.selectFilesToArchive")) }
        try checkSources(source, names: names, archive: listing.archive)
        if listing.encrypted { try test(listing.archive, password: password, control: control) }
        return try workspace.withJob { job in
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
    package func change(_ command: SevenZipCommand, listing: ArchiveListing, names: [String],
                       password: String?, control: OperationControl) throws -> ArchiveListing {
        for name in names { try validatePath(name) }
        return try workspace.withJob { job in
            let flags = listing.headersEncrypted ? ["-mhe=on"] : []
            return try update(command, listing: listing, flags: flags, names: names, directory: nil,
                              password: password, job: job, control: control)
        }
    }

    /// Перепроверяет возможность изменения непосредственно перед запуском 7‑Zip.
    private func update(_ command: SevenZipCommand, listing: ArchiveListing, flags: [String],
                               names: [String], directory: URL?, password: String?, job: URL,
                               control: OperationControl) throws -> ArchiveListing {
        guard listing.canModify else { throw ArchiveError(L10n.text("engine.thisArchiveIsReadOnly")) }
        let current = try read(listing.archive, password: password, control: control)
        guard current.canModify else { throw ArchiveError(L10n.text("engine.thisArchiveIsReadOnly")) }
        try run(command, flags: flags + ["-y", "-w\(job.path)"], archive: listing.archive,
                items: names, directory: directory, password: password, control: control)
        return try read(listing.archive, password: password, headersEncrypted: listing.headersEncrypted,
                        control: control)
    }

    /// Запускает проверку целостности архива без экспорта его содержимого.
    package func test(_ archive: URL, password: String?, control: OperationControl) throws {
        try run(.test, flags: [], archive: archive, password: password, control: control)
    }

    /// Распаковывает выбранные записи в промежуточный каталог и переносит их по назначению.
    package func extract(_ listing: ArchiveListing, paths: [String], to destination: URL,
                        policy: ConflictPolicy, pathMode: ArchivePathMode = .full, eliminateRoot: Bool = false,
                        restoreLinks: Bool = false,
                        password: String?, control: OperationControl) throws -> Int {
        try workspace.withJob { job in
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
    private func publishExtraction(root: URL, destination: URL, job: URL, policy: ConflictPolicy,
                                          pathMode: ArchivePathMode, links: Bool, control: OperationControl) throws -> Int {
        let pending = links ? try detachLinks(in: root, job: job, control: control) : []
        try validateTree(root, control: control)
        var count = try directoryContents(root).sorted(by: { $0.path < $1.path }).reduce(0) { count, item in
            count + (try files.place(item, in: destination, policy: policy, flatten: pathMode == .flat,
                              move: links, control: control))
        }
        for link in pending {
            try control.check()
            let parent = destination.appendingPathComponent(link.relative).deletingLastPathComponent()
            try validateLink(link.target, in: parent, root: destination)
            if contained(parent, in: destination), parent.resolvingSymlinksInPath().path == parent.standardizedFileURL.path {
                count += try files.place(link.staged, in: parent, policy: policy, move: true, control: control)
            } else {
                throw ArchiveError(L10n.text("engine.linkOutsideDestination"), detail: link.relative)
            }
        }
        return count
    }

    /// Отделяет проверенные символические ссылки и запоминает их относительные пути для переноса.
    private func detachLinks(in root: URL, job: URL, control: OperationControl) throws -> [PendingLink] {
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
    private func contained(_ file: URL, in root: URL) -> Bool {
        let base = root.standardizedFileURL.path
        let path = file.standardizedFileURL.path
        return path == base || path.hasPrefix(base.hasSuffix("/") ? base : base + "/")
    }

    /// Проверяет, что относительная ссылка ведёт на существующий объект внутри целевого каталога.
    private func validateLink(_ target: String, in folder: URL, root: URL) throws {
        let path = folder.appendingPathComponent(target).standardizedFileURL
        guard !target.hasPrefix("/"), contained(path, in: root),
              path.resolvingSymlinksInPath().path == path.path,
              manager.fileExists(atPath: path.path) else {
            throw ArchiveError(L10n.text("engine.unsupportedRelativeLink"),
                               detail: target)
        }
    }

    /// Извлекает одну обычную запись во временный рабочий каталог для редактора или вложенного архива.
    package func materialize(_ listing: ArchiveListing, path: String, password: String?,
                            control: OperationControl) throws -> URL {
        try validatePath(path)
        let work = try workspace.createJob()
        do {
            try unpack(listing, paths: [path], to: work, password: password, control: control)
            try validateTree(work, control: control)
            let output = work.appendingPathComponent(path)
            guard try output.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                throw ArchiveError(L10n.text("engine.theSelectedFileWasNotExtracted"), detail: path)
            }
            return output
        } catch {
            workspace.discardJob(work)
            throw error
        }
    }

    /// Вычисляет выбранную контрольную сумму через 7‑Zip и возвращает текстовый отчёт.
    package func hash(source: URL, names: [String], method: HashMethod, control: OperationControl) throws -> String {
        try run(.hash, flags: ["-scrc" + method.rawValue], archive: nil, items: names, directory: source,
                password: nil, control: control)
    }

    /// Запускает встроенный тест производительности 7‑Zip и возвращает отчёт движка.
    package func benchmark(control: OperationControl) throws -> String {
        try run(.benchmark, flags: ["-md21"], archive: nil, items: ["1"], password: nil, control: control)
    }
    /// Читает ограниченный объём байтов одной файловой записи прямо из потока 7‑Zip.
    package func preview(_ archive: URL, path: String, password: String?,
                        limit: Int = 16 * 1024 * 1024, control: OperationControl) throws -> ArchivePreview {
        precondition(limit > 0)
        try validatePath(path)
        let current = try read(archive, password: password, control: control)
        let matches = current.entries.filter { $0.path == path }
        guard matches.count == 1, let entry = matches.first, !entry.isDirectory, !entry.isLink else {
            throw ArchiveError(L10n.text("engine.couldNotSelectASingleFileToPreview"), detail: path)
        }
        let preview = try execute(.preview, flags: [], archive: archive, items: entry.rawPath.isEmpty ? [] : [entry.rawPath],
                                  directory: nil, password: password, limit: limit, control: control)
        if !preview.isTruncated, let size = entry.size, preview.data.count != size {
            throw ArchiveError(L10n.text("engine.previewSizeMismatch"), detail: path)
        }
        return preview
    }

    /// Проверяет выбранные записи и распаковывает их в промежуточную папку.
    private func unpack(_ listing: ArchiveListing, paths: [String], to destination: URL,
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
            if entry.isLink && !allowLinks { throw ArchiveError(L10n.text("engine.selectionContainsLink"), detail: entry.path) }
        }
        if let progress = control.progress {
            let files = entries.filter { !$0.isDirectory }
            let sizes = files.compactMap(\.size)
            if sizes.count == files.count {
                progress.setTotal(sizes.reduce(0.0) { $0 + Double($1) })
            }
        }
        if !selected.isEmpty && entries.isEmpty {
            throw ArchiveError(L10n.text("engine.theSelectedFilesWereNotFoundInTheArchive"))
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
    private func validatePath(_ path: String) throws {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.contains("\\"), !path.contains(where: { $0.isNewline || $0 == "\0" }),
              !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }),
              !(parts.first?.contains(":") ?? false) else {
            throw ArchiveError(L10n.text("engine.unsafeOrUnsupportedPathInsideTheArchive"), detail: path)
        }
    }

    /// Проверяет дерево распаковки и допускает к переносу обычные файлы и папки.
    private func validateTree(_ root: URL, control: OperationControl) throws {
        for url in try directoryContents(root) {
            try control.check()
            let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey])
            guard values.isSymbolicLink != true,
                  values.isRegularFile == true || values.isDirectory == true else {
                throw ArchiveError(L10n.text("engine.thisTypeOfItemCannotBeExtracted"), detail: url.lastPathComponent)
            }
            if values.isDirectory == true { try validateTree(url, control: control) }
        }
    }

    /// Читает элементы папки с типом объекта и признаком символической ссылки.
    private func directoryContents(_ url: URL) throws -> [URL] {
        try manager.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    }

    /// Проверяет, что архив назначения не входит в набор исходников.
    package func checkSources(_ source: URL, names: [String], archive: URL) throws {
        let archivePath = archive.resolvingSymlinksInPath().path
        for name in names {
            let input = source.appendingPathComponent(name).resolvingSymlinksInPath().path
            if archivePath == input || archivePath.hasPrefix(input + "/") {
                throw ArchiveError(L10n.text("engine.anArchiveCannotBeAddedToItself"), detail: name)
            }
        }
    }

    /// Запускает 7‑Zip и декодирует полный текстовый вывод в UTF‑8.
    @discardableResult
    private func run(_ command: SevenZipCommand, flags: [String], archive: URL?, items: [String] = [],
                            directory: URL? = nil, password: String?, control: OperationControl) throws -> String {
        let result = try execute(command, flags: flags, archive: archive, items: items, directory: directory,
                                 password: password, limit: nil, control: control)
        return String(decoding: result.data, as: UTF8.self)
    }

    /// Запускает процесс 7‑Zip, обслуживает ввод, диагностику и предел чтения бинарного вывода.
    private func execute(_ command: SevenZipCommand, flags: [String], archive: URL?, items: [String],
                                directory: URL?, password: String?, limit: Int?,
                                control: OperationControl) throws -> ArchivePreview {
        guard let executable = executable(for: control.settings) else {
            if !control.settings.customExecutable.isEmpty {
                throw ArchiveError(L10n.text("engine.theSelectedZipExecutableIsUnavailable"), detail: control.settings.customExecutable)
            }
            throw ArchiveError(L10n.text("engine.zipExecutableNotFound"),
                               detail: L10n.text("engine.installExecutableHelp"))
        }
        let task = Process()
        task.executableURL = executable
        task.currentDirectoryURL = directory
        let progress = (command == .add || command == .extract) ? control.progress : nil
        var options = try configuration.options(for: command, settings: control.settings)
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
        try control.start(SubprocessDriver(task))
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
                ? L10n.text("engine.passwordRequiredOrIncorrect")
                : L10n.text("engine.theZipOperationFailedExitCode", task.terminationStatus)
            throw ArchiveError(message, detail: String(result.suffix(6_000)), passwordRequired: needsPassword)
        }
        return ArchivePreview(data: data, isTruncated: isTruncated)
    }
}
