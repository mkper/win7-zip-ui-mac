import Arc7zDomain
import Combine
import Foundation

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
