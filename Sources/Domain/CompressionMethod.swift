import Foundation

package enum CompressionMethod: String, Identifiable, Sendable {
    case automatic, copy = "Copy", lzma2 = "LZMA2", lzma = "LZMA", ppmd = "PPMd", bzip2 = "BZip2"
    case deflate = "Deflate", deflate64 = "Deflate64"

    package var id: String { rawValue }

    /// Возвращает методы, которые интерфейс предлагает для выбранного формата архива.
    package static func available(for format: ArchiveFormat) -> [Self] {
        switch format {
        case .sevenZip: [.automatic, .lzma2, .lzma, .ppmd, .bzip2, .deflate, .deflate64, .copy]
        case .zip: [.automatic, .deflate, .deflate64, .bzip2, .lzma, .ppmd]
        default: [.automatic]
        }
    }

    /// Определяет фактический метод с учётом формата, автоматического выбора и уровня сжатия.
    package func effective(for format: ArchiveFormat, level: Compression) -> Self {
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
    package func dictionarySizes(for format: ArchiveFormat) -> [Int64] {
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

    package var fixedDictionary: Int64? {
        switch self {
        case .deflate: 32 * 1024
        case .deflate64: 64 * 1024
        default: nil
        }
    }

    package var wordSizes: ClosedRange<Int>? {
        switch self {
        case .lzma, .lzma2: 5...273
        case .ppmd: 2...16
        case .deflate, .deflate64: 3...258
        default: nil
        }
    }
}
