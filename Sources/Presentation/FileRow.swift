import Arc7zDomain
import Arc7zLocalization
import Foundation

struct FileRow: Identifiable, Sendable {
    var id: String { path }
    let path: String
    let name: String
    let isDirectory: Bool
    let isArchive: Bool
    let isLink: Bool
    let encrypted: Bool
    let size: Int64?
    let packedSize: Int64?
    let modified: String?
    let kind: String
    let crc: String?
    let attributes: String?
    let method: String?
    let localURL: URL?
    var comment: String?

    var sizeOrder: Int64 { size ?? -1 }
    var packedOrder: Int64 { packedSize ?? -1 }
    var modifiedOrder: String { modified ?? "" }
    var crcOrder: String { crc ?? "" }
    var sizeLabel: String { Self.formattedSize(size) }
    var packedLabel: String { Self.formattedSize(packedSize) }

    var modifiedLabel: String {
        guard let modified, modified.count >= 10 else { return L10n.text("common.unavailable") }
        let parts = modified.prefix(10).split(separator: "-")
        guard parts.count == 3 else { return modified }
        let date = L10n.text("file.modificationDate", parts[0], parts[1], parts[2])
        return date + modified.dropFirst(10).prefix(6)
    }

    var icon: String {
        if isLink { return "arrow.turn.up.right" }
        if isDirectory { return "folder.fill" }
        if isArchive { return "archivebox.fill" }
        switch name.split(separator: ".").last?.lowercased() {
        case "jpg", "jpeg", "png", "gif", "tiff", "webp", "heic", "svg": return "photo.fill"
        case "pdf": return "doc.richtext.fill"
        case "txt", "md", "rtf", "log": return "doc.text.fill"
        case "json", "js", "ts", "swift", "py", "html", "css", "xml": return "chevron.left.forwardslash.chevron.right"
        case "mp3", "aac", "wav", "flac", "m4a": return "music.note"
        case "mp4", "mov", "mkv", "avi": return "film.fill"
        default: return "doc.fill"
        }
    }

    /// Форматирует размер файла в человекочитаемых единицах или показывает отсутствие данных.
    static func formattedSize(_ count: Int64?, locale: Locale = .current) -> String {
        guard let count, count >= 0 else { return L10n.text("common.unavailable") }
        return formattedSize(Decimal(count), locale: locale)
    }

    /// Суммирует размеры через Decimal и форматирует общий объём.
    static func formattedTotalSize(_ sizes: some Sequence<Int64>) -> String {
        formattedSize(sizes.reduce(Decimal.zero) { $0 + Decimal(max(0, $1)) }, locale: .current)
    }

    /// Выбирает единицу от Bytes до PB с шагом 1024 и локализует числовую часть.
    private static func formattedSize(_ count: Decimal, locale: Locale) -> String {
        let units = ["units.bytes", "units.kb", "units.mb", "units.gb", "units.tb", "units.pb"]
        var value = count
        var unit = 0
        while value >= 1024 && unit < units.count - 1 {
            value /= 1024
            unit += 1
        }
        let number = value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
        return L10n.text("units.formattedSize", number, L10n.text(units[unit]))
    }

    /// Определяет отображаемый тип локального объекта по его свойствам и расширению.
    private static func kind(_ url: URL, directory: Bool, archive: Bool, link: Bool) -> String {
        if link { return L10n.text("file.link") }
        if directory { return L10n.text("file.folder") }
        let ext = url.pathExtension
        if archive { return L10n.text("file.archive", ext.uppercased()) }
        return ext.isEmpty ? L10n.text("file.file") : ext.uppercased()
    }

    /// Преобразует метаданные адаптера в строки панели.
    static func local(_ entries: [LocalEntry]) -> [Self] {
        entries.map { entry in
            let isArchive = !entry.isDirectory && ArchiveNaming.isArchive(entry.url)
            return Self(path: entry.url.path, name: entry.name, isDirectory: entry.isDirectory,
                        isArchive: isArchive, isLink: entry.isLink, encrypted: false,
                        size: entry.size, packedSize: nil, modified: entry.modified,
                        kind: kind(entry.url, directory: entry.isDirectory, archive: isArchive, link: entry.isLink),
                        crc: nil, attributes: nil, method: nil, localURL: entry.url)
        }
    }

    /// Формирует строки выбранной папки или плоское представление из индекса архива.
    static func archive(_ listing: ArchiveListing, prefix: String, flat: Bool = false) -> [Self] {
        let base = prefix.isEmpty ? "" : "\(prefix)/"
        var rows: [String: Self] = [:]
        for entry in listing.entries where entry.path.hasPrefix(base) {
            let relative = entry.path.dropFirst(base.count)
            guard !relative.isEmpty, let child = relative.split(separator: "/", maxSplits: 1).first else { continue }
            let name = flat ? relative : child
            let nested = name.count < relative.count
            let path = base + name
            if nested && rows[path] != nil { continue }
            let isDirectory = nested || entry.isDirectory
            let file = URL(fileURLWithPath: String(name))
            let archive = !isDirectory && ArchiveNaming.isArchive(file)
            rows[path] = Self(path: path, name: String(name), isDirectory: isDirectory, isArchive: archive,
                              isLink: !nested && entry.isLink, encrypted: !nested && entry.encrypted,
                              size: isDirectory ? nil : entry.size, packedSize: isDirectory ? nil : entry.packedSize,
                              modified: nested ? nil : entry.modified,
                              kind: kind(file, directory: isDirectory, archive: archive, link: !nested && entry.isLink),
                              crc: nested ? nil : entry.crc, attributes: nested ? nil : entry.attributes,
                              method: nested ? nil : entry.method, localURL: nil,
                              comment: nested ? nil : entry.comment)
        }
        return Array(rows.values)
    }
}
