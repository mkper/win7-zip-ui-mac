import Foundation

enum CompressionMethod: String, Identifiable, Sendable {
    case automatic, copy = "Copy", lzma2 = "LZMA2", lzma = "LZMA", ppmd = "PPMd", bzip2 = "BZip2"
    case deflate = "Deflate", deflate64 = "Deflate64"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .automatic: "Автоматически"
        case .copy: "Без сжатия"
        default: rawValue
        }
    }

    /// Возвращает методы, которые интерфейс предлагает для выбранного формата архива.
    static func available(for format: ArchiveFormat) -> [Self] {
        switch format {
        case .sevenZip: [.automatic, .lzma2, .lzma, .ppmd, .bzip2, .deflate, .deflate64, .copy]
        case .zip: [.automatic, .deflate, .deflate64, .bzip2, .lzma, .ppmd]
        default: [.automatic]
        }
    }

    /// Определяет фактический метод с учётом формата, автоматического выбора и уровня сжатия.
    func effective(for format: ArchiveFormat, level: Compression) -> Self {
        if level == .store { return .copy }
        if self == .automatic {
            switch format {
            case .sevenZip, .xz: return .lzma2
            case .zip, .gzip: return .deflate
            case .bzip2: return .bzip2
            case .tar, .wim: return .automatic
            }
        }
        return self
    }

    /// Возвращает допустимые размеры словаря в байтах для метода и формата.
    func dictionarySizes(for format: ArchiveFormat) -> [Int64] {
        switch self {
        case .lzma, .lzma2:
            (16...31).flatMap { exponent in [Int64(1) << exponent, Int64(3) << (exponent - 1)] }
                + [3840 * 1024 * 1024]
        case .ppmd:
            (20...(format == .zip ? 28 : 30)).map { Int64(1) << $0 }
        case .bzip2:
            (1...9).map { Int64($0) * 100 * 1024 }
        default: []
        }
    }

    var fixedDictionary: Int64? {
        switch self {
        case .deflate: 32 * 1024
        case .deflate64: 64 * 1024
        default: nil
        }
    }

    var wordSizes: ClosedRange<Int>? {
        switch self {
        case .lzma, .lzma2: 5...273
        case .ppmd: 2...16
        case .deflate, .deflate64: 3...258
        default: nil
        }
    }

    /// Формирует ключ метода для 7‑Zip с параметрами словаря и размера слова.
    func argument(for format: ArchiveFormat, dictionary: Int64?, word: Int?) -> String {
        let flag = format == .zip ? "-mm=" : "-m0="
        var properties = [rawValue]
        if let dictionary {
            properties.append("\(self == .ppmd ? "mem" : "d")=\(dictionary / 1024)k")
        }
        if let word { properties.append("\(self == .ppmd ? "o" : "fb")=\(word)") }
        return flag + properties.joined(separator: ":")
    }
}

struct ArchiveVolumeSize: Sendable {
    let bytes: Int64

    /// Разбирает целое число байтов с необязательной единицей и отклоняет дробное число байтов или переполнение.
    init?(_ text: String) {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let numeric = input.prefix { $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }
        let number = numeric.replacingOccurrences(of: ",", with: ".")
        guard number.range(of: #"^[0-9]+(\.[0-9]+)?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: number, locale: Locale(identifier: "en_US_POSIX")) else { return nil }

        let unit = input.dropFirst(numeric.count).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let exponent: Int
        switch unit {
        case "", "b", "bytes", "б", "байт": exponent = 0
        case "k", "kb", "kib", "кб": exponent = 10
        case "m", "mb", "mib", "мб": exponent = 20
        case "g", "gb", "gib", "гб": exponent = 30
        case "t", "tb", "tib", "тб": exponent = 40
        default: return nil
        }
        var total = value * Decimal(Int64(1) << exponent)
        var wholeBytes = Decimal.zero
        NSDecimalRound(&wholeBytes, &total, 0, .down)
        guard wholeBytes == total, total >= 1, total <= Decimal(Int64.max) else { return nil }
        bytes = NSDecimalNumber(decimal: wholeBytes).int64Value
    }

    /// Разбирает последовательность размеров томов, сохраняя порядок и десятичные разделители.
    static func series(_ text: String) -> [Self]? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if input.isEmpty { return [] }
        let pattern = #"[0-9]+(?:[.,][0-9]+)?(?:\h*[A-Za-zА-Яа-я]+)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        var end = input.startIndex
        var result: [Self] = []
        for match in regex.matches(in: input, range: NSRange(input.startIndex..., in: input)) {
            guard let range = Range(match.range, in: input),
                  input[end..<range.lowerBound].allSatisfy(\.isWhitespace),
                  let size = Self(String(input[range])) else { return nil }
            result.append(size)
            end = range.upperBound
            if end != input.endIndex, !input[end].isWhitespace { return nil }
        }
        return end == input.endIndex ? result : nil
    }
}

enum ArchiveUpdateMode: String, CaseIterable, Identifiable, Sendable {
    case add = "Добавлять и заменять"
    case update = "Добавлять и обновлять"
    case freshen = "Обновлять существующие"
    case synchronize = "Синхронизировать архив"

    var id: String { rawValue }
    var arguments: [String] {
        switch self {
        case .add: []
        case .update: ["-up1q1r2x1y2z1w2"]
        case .freshen: ["-up1q1r0x1y2z1w2"]
        case .synchronize: ["-up1q0r2x1y2z1w2"]
        }
    }
}

enum ArchiveEncryption: String, CaseIterable, Identifiable, Sendable {
    case aes256 = "AES256", zipCrypto = "ZipCrypto"
    var id: String { rawValue }
}

struct ArchiveCreationOptions: Sendable {
    let format: ArchiveFormat
    let compression: Compression
    var method: CompressionMethod = .automatic
    var dictionarySize: Int64?
    var volumeSize: ArchiveVolumeSize?
    var additionalVolumes: [ArchiveVolumeSize] = []
    let hideNames: Bool
    let solid: Bool
    var wordSize: Int?
    var solidSize: ArchiveVolumeSize?
    var threads: Int?
    var memoryLimit: ArchiveVolumeSize?
    var encryption: ArchiveEncryption = .aes256
    var sharedFiles = false
    var trashSources = false
    var flatten = false
    var storeHardLinks = false
    var preserveAccessTime = false
    var preserveCreationTime = false
    var selfExtracting = false

    var volumes: [ArchiveVolumeSize] { [volumeSize].compactMap { $0 } + additionalVolumes }
    var outputExtension: String { selfExtracting ? "command" : format.rawValue }

    /// Проверяет совместимость параметров и преобразует их в аргументы команды создания.
    func arguments(hasPassword: Bool) throws -> [String] {
        if selfExtracting && (format != .sevenZip || !volumes.isEmpty) {
            throw ArchiveError("Самораспаковывающийся файл поддерживает однотомный 7z.")
        }
        let effective = method.effective(for: format, level: compression)
        guard compression == .store || CompressionMethod.available(for: format).contains(method) else {
            throw ArchiveError("Этот метод сжатия недоступен для формата \(format.rawValue).")
        }
        if let dictionarySize, !effective.dictionarySizes(for: format).contains(dictionarySize) {
            throw ArchiveError("Этот размер словаря недоступен для метода \(effective.title).")
        }
        if let wordSize, effective.wordSizes?.contains(wordSize) != true {
            throw ArchiveError("Размер слова недоступен для выбранного метода.")
        }

        var flags = ["-y", "-sse", "-t\(format.engineName)"]
        if !format.singleFile { flags.append("-snl") }
        if format != .tar && format != .wim {
            flags.append("-mx\(format.singleFile ? max(1, compression.rawValue) : compression.rawValue)")
        }
        if compression != .store && (method != .automatic || dictionarySize != nil || wordSize != nil) {
            if format == .gzip || format == .bzip2 {
                if let dictionarySize { flags.append("-md=\(dictionarySize / 1024)k") }
                if let wordSize { flags.append("-mfb=\(wordSize)") }
            } else {
                flags.append(effective.argument(for: format, dictionary: dictionarySize, word: wordSize))
            }
        }
        flags += volumes.map { "-v\($0.bytes)b" }
        if let threads {
            guard (1...256).contains(threads) else { throw ArchiveError("Укажите от 1 до 256 потоков.") }
            flags.append("-mmt\(threads)")
        }
        if let memoryLimit { flags.append("-mmemuse=\(memoryLimit.bytes)b") }
        if sharedFiles { flags.append("-ssw") }
        if storeHardLinks && [.sevenZip, .tar, .wim].contains(format) { flags.append("-snh") }
        if preserveAccessTime && format.supportsEncryption { flags.append("-mta=on") }
        if preserveCreationTime && format.supportsEncryption { flags.append("-mtc=on") }
        if format == .sevenZip {
            let block = solidSize.map { "\($0.bytes)b" } ?? "on"
            flags.append(solid ? "-ms=\(block)" : "-ms=off")
            if hideNames && hasPassword { flags.append("-mhe=on") }
        } else if hasPassword {
            flags.append("-mem=\(encryption.rawValue)")
        }
        if hasPassword { flags.append("-p") }
        return flags
    }
}
