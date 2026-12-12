import Arc7zApplication
import Arc7zDomain
import Arc7zLocalization
import CryptoKit
import Darwin
import Foundation

package final class FileUtilities: LocalFiles, @unchecked Sendable {
    private let manager: FileManager
    private let workspace: any WorkspaceOperations
    private let blockSize = 1024 * 1024

    package init(workspace: any WorkspaceOperations, manager: FileManager = .default) {
        self.workspace = workspace
        self.manager = manager
    }

    /// Разрезает обычный файл на нумерованные части и публикует комплект после записи.
    package func split(_ source: URL, into destination: URL, size: Int64,
                      control: OperationControl) throws -> [URL] {
        guard size > 0, try source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw ArchiveError(L10n.text("fileTools.selectAFileAndEnterAPositivePartSize"))
        }
        let base = destination.appendingPathComponent(source.lastPathComponent)
        try requireNoParts(for: base)
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        return try workspace.withJob { work in
            var volumes: [(URL, URL)] = []
            var data = try input.read(upToCount: 1) ?? Data()
            repeat {
                try control.check()
                let suffix = String(format: "%03d", volumes.count + 1)
                let staged = work.appendingPathComponent(suffix)
                let target = base.appendingPathExtension(suffix)
                try data.write(to: staged, options: .withoutOverwriting)
                let output = try FileHandle(forWritingTo: staged)
                try output.seekToEnd()
                do {
                    defer { try? output.close() }
                    try copy(input, to: output, limit: size - Int64(data.count), control: control)
                }
                volumes.append((staged, target))
                data = try input.read(upToCount: 1) ?? Data()
            } while !data.isEmpty
            try requireNoParts(for: base)
            try publish(Array(volumes.reversed()), control: control)
            return volumes.map(\.1)
        }
    }

    /// Собирает последовательный комплект частей в новый файл после проверки входных данных.
    package func join(_ first: URL, into destination: URL, control: OperationControl) throws -> URL {
        guard partNumber(first.pathExtension) == 1 else { throw ArchiveError(L10n.text("fileTools.selectTheFirstPart")) }
        let base = first.deletingPathExtension()
        let parts = try parts(of: base)
        guard !parts.isEmpty, parts.enumerated().allSatisfy({ partNumber($0.element.pathExtension) == $0.offset + 1 }) else {
            throw ArchiveError(L10n.text("fileTools.theSetOfPartsHasAMissingOrDuplicate"), detail: base.path)
        }
        let target = destination.appendingPathComponent(base.lastPathComponent)
        try requireAvailable(target)
        return try workspace.withJob { work in
            let staged = work.appendingPathComponent("merged")
            try Data().write(to: staged, options: .withoutOverwriting)
            let output = try FileHandle(forWritingTo: staged)
            do {
                defer { try? output.close() }
                for part in parts {
                    let input = try FileHandle(forReadingFrom: part)
                    defer { try? input.close() }
                    try copy(input, to: output, limit: .max, control: control)
                }
                try output.synchronize()
            }
            try control.check()
            try manager.moveItem(at: staged, to: target)
            return target
        }
    }

    /// Разбирает номер части с требуемой длиной и десятичными цифрами.
    package func partNumber(_ suffix: String) -> Int? {
        guard suffix.count >= 3, suffix.utf8.allSatisfy({ (48...57).contains($0) }),
              let number = Int(suffix), number > 0 else { return nil }
        return number
    }

    /// Перечисляет и сортирует нумерованные части с заданным базовым именем.
    private func parts(of base: URL) throws -> [URL] {
        let siblings = try manager.contentsOfDirectory(at: base.deletingLastPathComponent(),
                                                       includingPropertiesForKeys: [.isRegularFileKey])
        return siblings.compactMap { url in
            if url.deletingPathExtension().lastPathComponent == base.lastPathComponent,
               let number = partNumber(url.pathExtension) { return (number, url) }
            return nil
        }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// Проверяет, что для базового имени ещё отсутствуют части.
    private func requireNoParts(for base: URL) throws {
        if let existing = try parts(of: base).first {
            throw ArchiveError(L10n.text("fileTools.aPartWithThatNameAlreadyExistsInThe"), detail: existing.path)
        }
    }

    /// Копирует ограниченное количество байтов блоками с промежуточными проверками отмены.
    private func copy(_ input: FileHandle, to output: FileHandle, limit: Int64, control: OperationControl) throws {
        var remaining = limit
        while remaining > 0 {
            try control.check()
            guard let data = try input.read(upToCount: Int(min(Int64(blockSize), remaining))), !data.isEmpty else { break }
            try output.write(contentsOf: data)
            remaining -= Int64(data.count)
        }
    }

    /// Возвращает смещение первого отличия между двумя файлами или отсутствие отличий.
    package func firstDifference(_ first: URL, _ second: URL, control: OperationControl) throws -> Int64? {
        let firstHandle = try FileHandle(forReadingFrom: first)
        defer { try? firstHandle.close() }
        let secondHandle = try FileHandle(forReadingFrom: second)
        defer { try? secondHandle.close() }
        var offset: Int64 = 0
        while true {
            try control.check()
            let left = try firstHandle.read(upToCount: blockSize) ?? Data()
            let right = try secondHandle.read(upToCount: blockSize) ?? Data()
            if left == right {
                if left.isEmpty { return nil }
                offset += Int64(left.count)
            } else {
                let firstMismatch = zip(left, right).enumerated().first { $0.element.0 != $0.element.1 }?.offset
                    ?? min(left.count, right.count)
                return offset + Int64(firstMismatch)
            }
        }
    }

    /// Создаёт исполняемую оболочку macOS с архивом 7z в конце файла.
    package func selfExtractor(from archive: URL, to output: URL, control: OperationControl) throws {
        let engineError = L10n.text("fileTools.selfExtractorEngineMissing")
            .replacingOccurrences(of: "'", with: "'\\''")
        let launcher = """
        #!/bin/sh
        set -eu
        engine=""
        for candidate in /opt/homebrew/bin/7zz /usr/local/bin/7zz 7zz 7z 7za; do
            if command -v "$candidate" >/dev/null 2>&1; then
                engine="$candidate"
                break
            fi
        done
        if [ -z "$engine" ]; then
            printf '%s\\n' '\(engineError)' >&2
            exit 1
        fi
        destination=${1:-$(dirname -- "$0")}
        exec "$engine" x -t7z "-o$destination" -- "$0"
        exit 1

        """
        try Data(launcher.utf8).write(to: output, options: .withoutOverwriting)
        let input = try FileHandle(forReadingFrom: archive)
        defer { try? input.close() }
        let stream = try FileHandle(forWritingTo: output)
        defer { try? stream.close() }
        try stream.seekToEnd()
        try copy(input, to: stream, limit: .max, control: control)
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: output.path)
    }

    /// Вычисляет SHA-256 обычного файла блоками с проверками отмены.
    package func digest(_ file: URL, control: OperationControl) throws -> String {
        guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw ArchiveError(L10n.text("fileTools.shaRequiresARegularFile"), detail: file.path)
        }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var sha = SHA256()
        while let data = try handle.read(upToCount: blockSize), !data.isEmpty {
            try control.check()
            sha.update(data: data)
        }
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Записывает контрольные суммы SHA-256 для файлов в каталоге манифеста.
    package func writeChecksums(_ files: [URL], output: URL, control: OperationControl) throws {
        let folder = output.deletingLastPathComponent().path
        let manifest = try files.map { file in
            guard file.deletingLastPathComponent().path == folder, !file.lastPathComponent.contains(where: \.isNewline) else {
                throw ArchiveError(L10n.text("fileTools.saveTheChecksumFileInTheSameFolderAs"))
            }
            return try digest(file, control: control) + "  " + file.lastPathComponent + "\n"
        }.joined()
        try control.check()
        try Data(manifest.utf8).write(to: output, options: .withoutOverwriting)
    }

    /// Сверяет контрольные суммы и возвращает отдельный результат для каждой строки манифеста.
    package func verifyChecksums(_ manifest: URL, control: OperationControl) throws -> [String] {
        let text = try String(contentsOf: manifest, encoding: .utf8)
        let lines = text.split(whereSeparator: \.isNewline)
        guard !lines.isEmpty else { throw ArchiveError(L10n.text("fileTools.theChecksumFileIsEmpty")) }
        return try lines.map { line in
            try control.check()
            let expected = line.prefix(64).lowercased()
            let tail = line.dropFirst(64)
            let name = String(tail.dropFirst(2))
            guard expected.count == 64, expected.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
                  tail.hasPrefix("  ") || tail.hasPrefix(" *"),
                  !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\0") else {
                throw ArchiveError(L10n.text("fileTools.expectedAShaChecksumAndAFileNameFrom"), detail: String(line))
            }
            let file = manifest.deletingLastPathComponent().appendingPathComponent(name)
            guard (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else {
                return L10n.text("fileTools.missingOrALink", name)
            }
            return try digest(file, control: control) == expected
                ? L10n.text("fileTools.matches", name) : L10n.text("fileTools.checksumMismatch", name)
        }
    }

    private let commentAttribute = "com.apple.metadata:kMDItemFinderComment"

    /// Читает комментарий Finder из расширенного атрибута самого объекта.
    package func comment(of file: URL) throws -> String {
        let size = getxattr(file.path, commentAttribute, nil, 0, 0, XATTR_NOFOLLOW)
        if size < 0 && errno == ENOATTR { return "" }
        guard size >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var data = Data(count: size)
        let received = data.withUnsafeMutableBytes { getxattr(file.path, commentAttribute, $0.baseAddress, size, 0, XATTR_NOFOLLOW) }
        guard received == size else { throw ArchiveError(L10n.text("fileTools.finderCommentChanged")) }
        return try PropertyListSerialization.propertyList(from: data, format: nil) as? String ?? ""
    }

    /// Записывает комментарий Finder в расширенный атрибут или удаляет его при пустом значении.
    package func setComment(_ value: String, for file: URL) throws {
        if value.isEmpty {
            if removexattr(file.path, commentAttribute, XATTR_NOFOLLOW) == 0 || errno == ENOATTR { return }
        } else {
            let data = try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
            let result = data.withUnsafeBytes { setxattr(file.path, commentAttribute, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW) }
            if result == 0 { return }
        }
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    /// Читает локальный каталог и при необходимости разворачивает вложенные папки в плоский список.
    package func entries(in url: URL, flat: Bool = false, control: OperationControl) throws -> [LocalEntry] {
        let properties: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey,
                                                 .fileSizeKey, .contentModificationDateKey]
        var urls = try manager.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(properties))
        if flat, let children = manager.enumerator(at: url, includingPropertiesForKeys: Array(properties),
                                                    options: [.skipsPackageDescendants]) {
            urls = []
            for case let child as URL in children {
                try control.check()
                let values = try? child.resourceValues(forKeys: [.isSymbolicLinkKey])
                if values?.isSymbolicLink == true { children.skipDescendants() }
                urls.append(child)
            }
        }
        let dateFormat = DateFormatter()
        dateFormat.locale = Locale(identifier: "en_US_POSIX")
        dateFormat.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return try urls.map { file in
            try control.check()
            let values = try? file.resourceValues(forKeys: properties)
            let link = values?.isSymbolicLink == true
            let resolved = link ? file.resolvingSymlinksInPath() : file
            let isDirectory = values?.isDirectory == true && values?.isPackage != true
                || (link && (try? resolved.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true)
            let prefix = url.path.hasSuffix("/") ? url.path : url.path + "/"
            let name = flat && file.path.hasPrefix(prefix) ? String(file.path.dropFirst(prefix.count)) : file.lastPathComponent
            return LocalEntry(url: file, name: name, isDirectory: isDirectory, isLink: link,
                              size: isDirectory ? nil : values?.fileSize.map(Int64.init),
                              modified: values?.contentModificationDate.map(dateFormat.string))
        }
    }

    package func isDirectory(_ url: URL) -> Bool? {
        var value = ObjCBool(false)
        guard manager.fileExists(atPath: url.path, isDirectory: &value) else { return nil }
        return value.boolValue
    }

    /// Разрешает символические ссылки перед сравнением путей.
    package func canonicalURL(_ url: URL) -> URL {
        url.resolvingSymlinksInPath()
    }

    package func version(of url: URL) throws -> FileVersion {
        let values = try manager.attributesOfItem(atPath: url.path)
        return FileVersion(modified: values[.modificationDate] as? Date,
                           size: (values[.size] as? NSNumber)?.uint64Value,
                           inode: (values[.systemFileNumber] as? NSNumber)?.uint64Value,
                           volume: (values[.systemNumber] as? NSNumber)?.uint64Value)
    }

    package func move(_ source: URL, to destination: URL) throws {
        try manager.moveItem(at: source, to: destination)
    }

    package func createDirectory(_ url: URL) throws {
        try manager.createDirectory(at: url, withIntermediateDirectories: false)
    }

    package func createEmptyFile(_ url: URL) throws {
        try Data().write(to: url, options: .withoutOverwriting)
    }

    package func trash(_ url: URL) throws {
        try manager.trashItem(at: url, resultingItemURL: nil)
    }

    package func link(_ source: URL, to destination: URL, symbolic: Bool) throws {
        if symbolic {
            try manager.createSymbolicLink(at: destination, withDestinationURL: source)
        } else {
            try manager.linkItem(at: source, to: destination)
        }
    }

    private func directoryContents(_ url: URL) throws -> [URL] {
        try manager.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    }

    /// Сообщает о конфликте, когда имя назначения уже занимает файл, папка или ссылка.
    package func requireAvailable(_ output: URL) throws {
        if itemExists(output) {
            throw ArchiveError(L10n.text("engine.aFileWithThatNameAlreadyExistsInThe"), detail: output.path)
        }
    }

    /// Перемещает подготовленные файлы по назначению и удаляет результаты этого переноса при ошибке.
    package func publish(_ targets: [(URL, URL)], control: OperationControl) throws {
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

    /// Копирует или переносит объект, применяя плоский режим и выбранное правило конфликтов.
    package func place(_ item: URL, in folder: URL, policy: ConflictPolicy,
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
            throw ArchiveError(L10n.text("engine.chooseAnActionForMatchingNames"))
        }
    }

    /// Выполняет перенос или копирование одного объекта в указанный путь.
    private func transferFile(_ source: URL, to destination: URL, move: Bool) throws {
        if move { try manager.moveItem(at: source, to: destination) }
        else { try manager.copyItem(at: source, to: destination) }
    }

    /// Находит свободное имя с числовым суффиксом, сохраняя расширение файла.
    private func uniqueName(_ file: URL, isFolder: Bool) -> URL {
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
    package func itemExists(_ url: URL) -> Bool {
        manager.fileExists(atPath: url.path) || (try? manager.destinationOfSymbolicLink(atPath: url.path)) != nil
    }
}
