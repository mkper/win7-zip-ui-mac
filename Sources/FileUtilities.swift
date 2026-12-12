import Darwin
import Foundation
import CryptoKit

enum ArchivePathMode: String, CaseIterable, Identifiable, Sendable {
    case full = "С подпапками"
    case flat = "Без подпапок"
    var id: String { rawValue }
}

enum HashMethod: String, CaseIterable, Identifiable, Sendable {
    case crc32 = "CRC32", crc64 = "CRC64", sha256 = "SHA256", sha1 = "SHA1", md5 = "MD5"
    case sha384 = "SHA384", sha512 = "SHA512", sha3 = "SHA3-256", xxh64 = "XXH64", blake2sp = "BLAKE2SP"
    var id: String { rawValue }
}

enum FileUtilities {
    private static let manager = FileManager.default
    private static let blockSize = 1024 * 1024

    /// Разрезает обычный файл на нумерованные части и публикует комплект после записи.
    static func split(_ source: URL, into destination: URL, size: Int64,
                      control: OperationControl) throws -> [URL] {
        guard size > 0, try source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw ArchiveError("Выберите файл и положительный размер части.")
        }
        let base = destination.appendingPathComponent(source.lastPathComponent)
        try requireNoParts(for: base)
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        return try ArchiveEngine.withJob { work in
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
            try ArchiveEngine.publish(Array(volumes.reversed()), control: control)
            return volumes.map(\.1)
        }
    }

    /// Собирает последовательный комплект частей в новый файл после проверки входных данных.
    static func join(_ first: URL, into destination: URL, control: OperationControl) throws -> URL {
        guard partNumber(first.pathExtension) == 1 else { throw ArchiveError("Выберите первую часть .001.") }
        let base = first.deletingPathExtension()
        let parts = try parts(of: base)
        guard !parts.isEmpty, parts.enumerated().allSatisfy({ partNumber($0.element.pathExtension) == $0.offset + 1 }) else {
            throw ArchiveError("В наборе частей есть пропуск или повтор номера.", detail: base.path)
        }
        let target = destination.appendingPathComponent(base.lastPathComponent)
        try ArchiveEngine.requireAvailable(target)
        return try ArchiveEngine.withJob { work in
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
    static func partNumber(_ suffix: String) -> Int? {
        guard suffix.count >= 3, suffix.utf8.allSatisfy({ (48...57).contains($0) }),
              let number = Int(suffix), number > 0 else { return nil }
        return number
    }

    /// Перечисляет и сортирует нумерованные части с заданным базовым именем.
    private static func parts(of base: URL) throws -> [URL] {
        let siblings = try manager.contentsOfDirectory(at: base.deletingLastPathComponent(),
                                                       includingPropertiesForKeys: [.isRegularFileKey])
        return siblings.compactMap { url in
            if url.deletingPathExtension().lastPathComponent == base.lastPathComponent,
               let number = partNumber(url.pathExtension) { return (number, url) }
            return nil
        }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// Проверяет, что для базового имени ещё отсутствуют части.
    private static func requireNoParts(for base: URL) throws {
        if let existing = try parts(of: base).first {
            throw ArchiveError("В папке назначения уже есть часть с таким именем.", detail: existing.path)
        }
    }

    /// Копирует ограниченное количество байтов блоками с промежуточными проверками отмены.
    private static func copy(_ input: FileHandle, to output: FileHandle, limit: Int64, control: OperationControl) throws {
        var remaining = limit
        while remaining > 0 {
            try control.check()
            guard let data = try input.read(upToCount: Int(min(Int64(blockSize), remaining))), !data.isEmpty else { break }
            try output.write(contentsOf: data)
            remaining -= Int64(data.count)
        }
    }

    /// Возвращает смещение первого отличия между двумя файлами или отсутствие отличий.
    static func firstDifference(_ first: URL, _ second: URL, control: OperationControl) throws -> Int64? {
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
    static func selfExtractor(from archive: URL, to output: URL, control: OperationControl) throws {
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
            printf '%s\\n' 'Install 7-Zip (7zz) before opening this archive.' >&2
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
    static func digest(_ file: URL, control: OperationControl) throws -> String {
        guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw ArchiveError("Для вычисления SHA-256 нужен обычный файл.", detail: file.path)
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
    static func writeChecksums(_ files: [URL], output: URL, control: OperationControl) throws {
        let folder = output.deletingLastPathComponent().path
        let manifest = try files.map { file in
            guard file.deletingLastPathComponent().path == folder, !file.lastPathComponent.contains(where: \.isNewline) else {
                throw ArchiveError("Поместите файл контрольных сумм рядом с выбранными файлами.")
            }
            return try digest(file, control: control) + "  " + file.lastPathComponent + "\n"
        }.joined()
        try control.check()
        try Data(manifest.utf8).write(to: output, options: .withoutOverwriting)
    }

    /// Сверяет контрольные суммы и возвращает отдельный результат для каждой строки манифеста.
    static func verifyChecksums(_ manifest: URL, control: OperationControl) throws -> [String] {
        let text = try String(contentsOf: manifest, encoding: .utf8)
        let lines = text.split(whereSeparator: \.isNewline)
        guard !lines.isEmpty else { throw ArchiveError("Файл контрольных сумм пуст.") }
        return try lines.map { line in
            try control.check()
            let expected = line.prefix(64).lowercased()
            let tail = line.dropFirst(64)
            let name = String(tail.dropFirst(2))
            guard expected.count == 64, expected.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
                  tail.hasPrefix("  ") || tail.hasPrefix(" *"),
                  !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\0") else {
                throw ArchiveError("Ожидается SHA-256 и имя файла из той же папки.", detail: String(line))
            }
            let file = manifest.deletingLastPathComponent().appendingPathComponent(name)
            guard (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else {
                return "\(name) — отсутствует или является ссылкой"
            }
            return try digest(file, control: control) == expected
                ? "\(name) — совпадает" : "\(name) — контрольная сумма отличается"
        }
    }

    private static let commentAttribute = "com.apple.metadata:kMDItemFinderComment"

    /// Читает комментарий Finder из расширенного атрибута самого объекта.
    static func comment(of file: URL) throws -> String {
        let size = getxattr(file.path, commentAttribute, nil, 0, 0, XATTR_NOFOLLOW)
        if size < 0 && errno == ENOATTR { return "" }
        guard size >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var data = Data(count: size)
        let received = data.withUnsafeMutableBytes { getxattr(file.path, commentAttribute, $0.baseAddress, size, 0, XATTR_NOFOLLOW) }
        guard received == size else { throw ArchiveError("Комментарий Finder изменился при чтении.") }
        return try PropertyListSerialization.propertyList(from: data, format: nil) as? String ?? ""
    }

    /// Записывает комментарий Finder в расширенный атрибут или удаляет его при пустом значении.
    static func setComment(_ value: String, for file: URL) throws {
        if value.isEmpty {
            if removexattr(file.path, commentAttribute, XATTR_NOFOLLOW) == 0 || errno == ENOATTR { return }
        } else {
            let data = try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
            let result = data.withUnsafeBytes { setxattr(file.path, commentAttribute, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW) }
            if result == 0 { return }
        }
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}

struct FileVersion: Equatable, Sendable {
    let modified: Date?
    let size: UInt64?
    let inode: UInt64?
    let volume: UInt64?

    /// Снимком размера, даты и номера файла фиксирует версию архива для проверки перед записью.
    init(_ file: URL) throws {
        let values = try FileManager.default.attributesOfItem(atPath: file.path)
        modified = values[.modificationDate] as? Date
        size = (values[.size] as? NSNumber)?.uint64Value
        inode = (values[.systemFileNumber] as? NSNumber)?.uint64Value
        volume = (values[.systemNumber] as? NSNumber)?.uint64Value
    }
}
