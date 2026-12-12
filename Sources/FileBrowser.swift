import AppKit
import Foundation
import UniformTypeIdentifiers

enum BrowserLocation: Equatable, Sendable {
    case folder(URL)
    case archive(URL, String)

    /// Сравнивает путь, режим просмотра и внутренний путь архива для двух адресов панели.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.url.path == rhs.url.path && lhs.isArchive == rhs.isArchive && lhs.prefix == rhs.prefix
    }

    var url: URL {
        switch self {
        case .folder(let url), .archive(let url, _): url
        }
    }

    var prefix: String {
        if case .archive(_, let prefix) = self { return prefix }
        return ""
    }

    var isArchive: Bool {
        if case .archive = self { return true }
        return false
    }

    var editablePath: String {
        if case .archive(let url, let prefix) = self, !prefix.isEmpty {
            return "\(url.path)::/\(prefix)"
        }
        return url.path
    }

    var parent: BrowserLocation? {
        switch self {
        case .folder(let url):
            return url.path == "/" ? nil : .folder(url.deletingLastPathComponent())
        case .archive(let url, let prefix):
            guard !prefix.isEmpty else { return .folder(url.deletingLastPathComponent()) }
            return .archive(url, prefix.split(separator: "/").dropLast().joined(separator: "/"))
        }
    }
}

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
        guard let modified, modified.count >= 10 else { return "—" }
        let parts = modified.prefix(10).split(separator: "-")
        guard parts.count == 3 else { return modified }
        return "\(parts[2]).\(parts[1]).\(parts[0])" + modified.dropFirst(10).prefix(6)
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
    static func formattedSize(_ count: Int64?) -> String {
        guard let count, count >= 0 else { return "—" }
        return formattedSize(Decimal(count))
    }

    /// Суммирует размеры через Decimal и форматирует общий объём.
    static func formattedTotalSize(_ sizes: some Sequence<Int64>) -> String {
        formattedSize(sizes.reduce(Decimal.zero) { $0 + Decimal(max(0, $1)) })
    }

    /// Выбирает единицу от Bytes до PB с шагом 1024 и локализует числовую часть.
    private static func formattedSize(_ count: Decimal) -> String {
        let units = ["Bytes", "KB", "MB", "GB", "TB", "PB"]
        var value = count
        var unit = 0
        while value >= 1024 && unit < units.count - 1 {
            value /= 1024
            unit += 1
        }
        let number = value.formatted(.number.precision(.fractionLength(0...2))
            .locale(Locale(identifier: "ru_RU")))
        return number + "\u{00a0}" + units[unit]
    }

    /// Определяет отображаемый тип локального объекта по его свойствам и расширению.
    private static func kind(_ url: URL, directory: Bool, archive: Bool, link: Bool) -> String {
        if link { return "Ссылка" }
        if directory { return "Папка" }
        let ext = url.pathExtension
        if archive { return "Архив \(ext.uppercased())" }
        return ext.isEmpty ? "Файл" : ext.uppercased()
    }

    /// Читает локальный каталог и при необходимости разворачивает вложенные папки в плоский список.
    static func directory(_ url: URL, flat: Bool = false, control: OperationControl) throws -> [Self] {
        let properties: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey,
                                                 .fileSizeKey, .contentModificationDateKey]
        let manager = FileManager.default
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
            let isArchive = !isDirectory && ArchiveEngine.isArchive(file)
            let prefix = url.path.hasSuffix("/") ? url.path : url.path + "/"
            let name = flat && file.path.hasPrefix(prefix) ? String(file.path.dropFirst(prefix.count)) : file.lastPathComponent
            return Self(path: file.path, name: name, isDirectory: isDirectory,
                        isArchive: isArchive, isLink: link, encrypted: false,
                        size: isDirectory ? nil : values?.fileSize.map(Int64.init), packedSize: nil,
                        modified: values?.contentModificationDate.map(dateFormat.string),
                        kind: kind(file, directory: isDirectory, archive: isArchive, link: link),
                        crc: nil, attributes: nil, method: nil, localURL: file)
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
            let archive = !isDirectory && ArchiveEngine.isArchive(file)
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

@MainActor
final class BrowserPanel: ObservableObject, Identifiable {
    let id = UUID()
    @Published var location: BrowserLocation
    @Published var rows: [FileRow] = []
    @Published var selection: Set<FileRow.ID> = []
    @Published var search = ""
    @Published var sort = [KeyPathComparator(\FileRow.name, comparator: .localizedStandard)]
    @Published var listing: ArchiveListing?
    @Published var flat = false
    private(set) var back: [BrowserLocation] = []
    private(set) var forward: [BrowserLocation] = []
    private var archivePassword: String?

    /// Создаёт панель с заданной начальной локальной папкой.
    init(folder: URL) { location = .folder(folder) }

    var selected: [FileRow] { rows.filter { selection.contains($0.id) } }
    var password: String? { archivePassword }
    /// Сохраняет введённый пароль архива в памяти панели.
    func cachePassword(_ password: String) { archivePassword = password }

    /// Применяет поиск по имени и настройки видимости к строкам панели.
    func visibleRows(showHidden: Bool) -> [FileRow] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = rows.filter { row in
            (showHidden || location.isArchive || !row.name.split(separator: "/").contains { $0.hasPrefix(".") })
                && (query.isEmpty || row.name.localizedStandardContains(query))
        }
        return visible.filter(\.isDirectory).sorted(using: sort)
            + visible.filter { !$0.isDirectory }.sorted(using: sort)
    }

    enum Navigation { case normal, back, forward, refresh }

    /// Показывает новое расположение и обновляет историю навигации в соответствии со способом перехода.
    func show(_ destination: BrowserLocation, rows: [FileRow], listing: ArchiveListing?,
              password: String?, navigation: Navigation) {
        let changed = destination != location
        if changed {
            switch navigation {
            case .normal: back.append(location); forward.removeAll()
            case .back: _ = back.popLast(); forward.append(location)
            case .forward: _ = forward.popLast(); back.append(location)
            case .refresh: break
            }
            if back.count > 64 { back.removeFirst() }
            selection = []
            search = ""
        } else {
            selection.formIntersection(rows.map(\.id))
        }
        location = destination
        self.rows = rows
        self.listing = listing
        archivePassword = password
    }

    /// Перестраивает представление изменённого архива с сохранением доступного пути.
    func update(_ listing: ArchiveListing, password: String?) {
        var destination = location
        while !destination.prefix.isEmpty
            && !listing.entries.contains(where: {
                ($0.isDirectory && $0.path == destination.prefix) || $0.path.hasPrefix(destination.prefix + "/")
            }) {
            guard let parent = destination.parent else { break }
            destination = parent
        }
        show(destination, rows: FileRow.archive(listing, prefix: destination.prefix, flat: flat), listing: listing,
             password: password, navigation: .refresh)
    }
}
