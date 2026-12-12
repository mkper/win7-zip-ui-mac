import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

enum BrowserAction: String, CaseIterable, Identifiable {
    case add, extract, test, copy, move, delete, info

    var id: String { rawValue }
    var label: String {
        switch self {
        case .add: "Добавить"
        case .extract: "Извлечь"
        case .test: "Проверить"
        case .copy: "Копировать"
        case .move: "Переместить"
        case .delete: "Удалить"
        case .info: "Сведения"
        }
    }
    var icon: String {
        switch self {
        case .add: "plus"
        case .extract: "arrow.down.to.line"
        case .test: "checkmark.shield"
        case .copy: "document.on.document"
        case .move: "arrow.right"
        case .delete: "trash"
        case .info: "info.circle"
        }
    }
    var shortcut: String {
        switch self {
        case .add: "⌘⇧A"
        case .extract: "⌘E"
        case .test: "⌘T"
        case .copy: "F5"
        case .move: "F6"
        case .delete: "⌘⌫"
        case .info: "⌘I"
        }
    }
}

struct BrowserProblem: Identifiable {
    let id = UUID()
    let title: String
    let detail: String?
}

enum BrowserDialog: Identifiable {
    case create(CreateRequest)
    case extract(ExtractRequest)
    case password(PasswordRequest)
    case rename(NameRequest)
    case confirm(ConfirmRequest)
    case info(InfoRequest)
    case preview(PreviewRequest)
    case transfer(TransferRequest)
    case progress(ArchiveProgressRequest)
    case tools(ToolRequest)
    case report(ReportRequest)
    case editor(EditorRequest)

    var id: UUID {
        switch self {
        case .create(let value): value.id
        case .extract(let value): value.id
        case .password(let value): value.id
        case .rename(let value): value.id
        case .confirm(let value): value.id
        case .info(let value): value.id
        case .preview(let value): value.id
        case .transfer(let value): value.id
        case .progress(let value): value.id
        case .tools(let value): value.id
        case .report(let value): value.id
        case .editor(let value): value.id
        }
    }
}

struct CreateRequest: Identifiable {
    let id = UUID()
    let source: URL
    let names: [String]
    let initialName: String
    let initialDestination: URL
    let panel: BrowserPanel
}

struct ExtractRequest: Identifiable {
    let id = UUID()
    let archive: URL
    let selected: [FileRow]
    let initialDestination: URL
    let panel: BrowserPanel
    var remaining: [URL] = []
}

struct PasswordRequest: Identifiable {
    let id = UUID()
    let archive: URL
    let retry: Bool
    let submit: (String) -> Void
}

struct NameRequest: Identifiable {
    let id = UUID()
    let title: String
    let oldName: String
    var acceptsPattern = false
    let submit: (String) -> Void
}

struct ConfirmRequest: Identifiable {
    let id = UUID()
    let detail: String
    var title = "Удалить объекты?"
    var button = "Удалить"
    let submit: () -> Void
}

struct InfoRequest: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let icon: String
    let fields: [(String, String)]
}

struct PreviewRequest: Identifiable {
    enum Content {
        case local(URL)
        case archive(ArchivePreview)
    }

    let id = UUID()
    let title: String
    let content: Content
}

struct TransferRequest: Identifiable {
    let id = UUID()
    let items: [FileRow]
    let initialDestination: URL
    let move: Bool
    let panel: BrowserPanel
}

enum FileTool: String, CaseIterable, Identifiable {
    case split = "Разрезать файл"
    case join = "Объединить части"
    case hash = "Вычислить контрольные суммы"
    case makeChecksum = "Создать файл SHA-256"
    case verifyChecksum = "Проверить файл SHA-256"
    case compare = "Сравнить два файла"
    case comment = "Комментарий Finder"
    case symbolicLink = "Создать символическую ссылку"
    case hardLink = "Создать жёсткую ссылку"
    var id: String { rawValue }
}

struct ToolRequest: Identifiable {
    let id = UUID()
    let tool: FileTool
    let items: [URL]
    let initial: URL
    var initialValue = ""
}

enum FinderArchiveAction: String {
    case add, zip, sevenZip, extract, test, hash, makeChecksum, verifyChecksum
}

struct ReportRequest: Identifiable {
    let id = UUID()
    let title: String
    let text: String
}

struct EditorRequest: Identifiable {
    let id = UUID()
    let name: String
    let file: URL
    let listing: ArchiveListing
    let prefix: String
    let password: String?
    let originalVersion: FileVersion
}

@MainActor
final class ArchiveProgressRequest: Identifiable {
    let id = UUID()
    let title: String
    let archiveName: String
    let progress = ArchiveProgress()
    let conflicts = ArchiveConflicts()
    var hasAppeared = false

    /// Создаёт состояние окна прогресса и отдельный обработчик конфликтов для операции.
    init(title: String, archiveName: String) {
        self.title = title
        self.archiveName = archiveName
    }
}

@MainActor
final class BrowserModel: ObservableObject {
    let primary: BrowserPanel
    let secondary: BrowserPanel
    @Published var activeID: UUID
    @Published var split = false
    @Published var showHidden = false
    @Published var sidebarVisible = true
    @Published var dialog: BrowserDialog?
    @Published var problem: BrowserProblem?
    @Published var activity: String?
    @Published var notice: String?
    @Published var recent: [URL]
    @Published private(set) var settings = ArchiveSettings.load()
    @Published var pathFocus = 0
    @Published var searchFocus = 0

    private var control: OperationControl?
    @Published private(set) var archiveOperation: ArchiveProgressRequest?
    private var nestedParents: [URL: BrowserLocation] = [:]
    private var leasedJobs: Set<URL> = []
    private var busyCompletion: (() -> Void)?
    private var afterDialog: (() -> Void)?
    private var started = false
    private var panelObservation: AnyCancellable?
    private let historyFile = ArchiveEngine.temporaryRoot.appendingPathComponent("recent.json")

    /// Инициализирует обе панели, восстанавливает недавние архивы и подписывает интерфейс на изменения панелей.
    init() {
        let initial = ArchiveEngine.initialFolder
        primary = BrowserPanel(folder: initial)
        secondary = BrowserPanel(folder: initial)
        activeID = primary.id
        let paths = (try? Data(contentsOf: historyFile)).flatMap { try? JSONDecoder().decode([String].self, from: $0) }
        recent = (paths ?? []).map { URL(fileURLWithPath: $0) }
        panelObservation = primary.objectWillChange.merge(with: secondary.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
    }

    var active: BrowserPanel { activeID == secondary.id ? secondary : primary }
    var other: BrowserPanel { activeID == secondary.id ? primary : secondary }
    var busy: Bool { activity != nil }

    /// Выполняет начальную загрузку папки один раз за время жизни модели.
    func start() {
        guard !started else { return }
        started = true
        if !busy { navigate(primary.location, in: primary, navigation: .refresh) }
    }

    /// Устанавливает панель, к которой будут применяться команды меню и клавиатуры.
    func activate(_ panel: BrowserPanel) {
        if split || panel.id == primary.id { activeID = panel.id }
    }

    /// Переключает двухпанельный вид и при первом открытии загружает правую панель.
    func toggleSplit() {
        split.toggle()
        if split {
            if secondary.rows.isEmpty, !busy { navigate(secondary.location, in: secondary, navigation: .refresh) }
        } else {
            activeID = primary.id
        }
    }

    /// Меняет видимость скрытых файлов и убирает их из выделения локальных панелей.
    func toggleHidden() {
        showHidden.toggle()
        if !showHidden {
            for panel in [primary, secondary] where !panel.location.isArchive {
                panel.selection.formIntersection(panel.visibleRows(showHidden: false).map(\.id))
            }
        }
    }

    /// Выделяет все объекты, видимые в активной панели с учётом фильтра.
    func selectAll() { active.selection = Set(active.visibleRows(showHidden: showHidden).map(\.id)) }

    var preferences: BrowserPreferences { settings.browserPreferences }

    /// Изменяет копию настроек вида и сохраняет её вместе с настройками приложения.
    func changePreferences(_ transform: (inout BrowserPreferences) -> Void) {
        var value = settings
        var preferences = value.browserPreferences
        transform(&preferences)
        value.browser = preferences
        do { try saveSettings(value) } catch { showProblem(error) }
    }

    /// Добавляет текущую локальную папку в избранное или убирает её оттуда.
    func toggleFavorite() {
        guard !active.location.isArchive else { return }
        let path = active.location.url.path
        changePreferences {
            if $0.favorites.contains(path) { $0.favorites.removeAll { $0 == path } }
            else { $0.favorites.append(path) }
        }
    }

    /// Открывает локальную папку из избранного или истории в активной панели.
    func openFolder(_ path: String) { navigate(.folder(URL(fileURLWithPath: path)), in: active) }

    /// Сбрасывает, инвертирует или изменяет выделение по типу выбранных файлов.
    func changeSelection(invert: Bool = false, byType: Bool = false, remove: Bool = false) {
        let panel = active
        let rows = panel.visibleRows(showHidden: showHidden)
        if invert {
            panel.selection = Set(rows.map(\.id)).subtracting(panel.selection)
        } else if byType {
            let chosen = Set(panel.selected.map(\.kind))
            let matches = rows.filter { chosen.contains($0.kind) }.map(\.id)
            if remove { panel.selection.subtract(matches) } else { panel.selection.formUnion(matches) }
        } else {
            panel.selection.removeAll()
        }
    }

    /// Запрашивает маску, затем добавляет совпадения к выделению или снимает выделение с них.
    func selectByMask(remove: Bool = false) {
        let panel = active
        dialog = .rename(.init(title: remove ? "Снять выделение по маске" : "Выделить по маске",
                               oldName: "", acceptsPattern: true) { pattern in
            do {
                let regex = try FileMask.expression(pattern)
                let matches = panel.visibleRows(showHidden: self.showHidden).filter { row in
                    regex.firstMatch(in: row.name, range: NSRange(row.name.startIndex..., in: row.name)) != nil
                }.map(\.id)
                if remove { panel.selection.subtract(matches) } else { panel.selection.formUnion(matches) }
            } catch { self.showProblem(error) }
        })
    }

    /// Переключает плоский режим активной панели и заново загружает список.
    func toggleFlat() {
        guard !busy else { return }
        active.flat.toggle()
        refresh(active)
    }

    /// Обновляет локальные панели по таймеру, когда включено автообновление и интерфейс свободен.
    func refreshIfEnabled() {
        guard preferences.autoRefresh, !busy, dialog == nil else { return }
        refreshVisibleFolders()
    }

    /// Открывает внешний архив или откладывает открытие до завершения текущей операции.
    func openArchive(_ url: URL) {
        if busy {
            busyCompletion = { [weak self] in self?.openArchive(url) }
        } else {
            navigate(.archive(url, ""), in: active)
        }
    }

    /// Показывает системный выбор архивного файла и открывает выбранный путь.
    func chooseArchive() {
        choose(title: "Открыть архив", initial: localFolder(active), files: true, directories: false) { urls in
            guard let url = urls.first else { return }
            self.openArchive(url)
        }
    }

    /// Направляет запрос службы Finder к созданию, извлечению, проверке или вычислению контрольных сумм.
    func useFinderService(_ action: FinderArchiveAction, files: [URL]) {
        guard !busy, let first = files.first else { return }
        switch action {
        case .add, .zip, .sevenZip:
            do {
                let request = try creationRequest(files, in: active)
                if action == .add {
                    dialog = .create(request)
                } else {
                    let format: ArchiveFormat = action == .zip ? .zip : .sevenZip
                    let options = ArchiveCreationOptions(format: format, compression: settings.compression,
                                                         hideNames: false, solid: format == .sevenZip && settings.solid)
                    create(request, name: request.initialName, destination: request.initialDestination,
                           options: options, password: "")
                }
            } catch { showProblem(error) }
        case .extract:
            dialog = .extract(.init(archive: first, selected: [], initialDestination: first.deletingLastPathComponent(),
                                    panel: active, remaining: Array(files.dropFirst())))
        case .test: testArchives(files, password: nil, checked: 0)
        case .hash: openTool(.hash, files: files)
        case .makeChecksum: openTool(.makeChecksum, files: files)
        case .verifyChecksum:
            guard files.count == 1 else {
                showProblem(ArchiveError("Выберите один файл контрольных сумм SHA-256."))
                return
            }
            openTool(.verifyChecksum, files: files)
        }
    }

    /// Открывает системный выбор папки для перехода в активной панели.
    func chooseDirectory() {
        let panel = active
        chooseFolder(title: "Перейти в папку", initial: localFolder(panel)) { folder in
            self.navigate(.folder(folder), in: panel)
        }
    }

    /// Запрашивает один каталог и возвращает его в обработчик выбора.
    func chooseFolder(title: String, initial: URL, completion: @escaping (URL) -> Void) {
        choose(title: title, initial: initial, files: false, directories: true) { urls in
            if let first = urls.first { completion(first) }
        }
    }

    /// Запрашивает один исполняемый файл движка и возвращает выбранный путь.
    func chooseEngine(initial: URL, completion: @escaping (URL) -> Void) {
        choose(title: "Выбрать движок 7‑Zip", initial: initial, files: true, directories: false) { urls in
            if let file = urls.first { completion(file) }
        }
    }

    /// Сохраняет настройки на диск и применяет их к текущему сеансу.
    func saveSettings(_ value: ArchiveSettings) throws {
        try value.save()
        settings = value
    }

    /// Показывает системную панель выбора с заданным набором допустимых объектов.
    private func choose(title: String, initial: URL, files: Bool, directories: Bool, multiple: Bool = false,
                        completion: @escaping ([URL]) -> Void) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.prompt = files && !directories ? "Открыть" : "Выбрать"
        panel.directoryURL = initial
        panel.canChooseFiles = files
        panel.canChooseDirectories = directories
        panel.allowsMultipleSelection = multiple
        panel.canCreateDirectories = directories
        panel.treatsFilePackagesAsDirectories = false
        panel.begin { response in
            if response == .OK { completion(panel.urls) }
        }
    }

    /// Загружает папку или архив, обновляя историю навигации и запрашивая пароль при необходимости.
    func navigate(_ destination: BrowserLocation, in panel: BrowserPanel,
                  navigation: BrowserPanel.Navigation = .normal, enteredPassword: String? = nil,
                  didPrompt: Bool = false) {
        guard !busy else { return }
        switch destination {
        case .folder(let folder):
            let flat = panel.flat
            run("Чтение папки…", job: { try FileRow.directory(folder, flat: flat, control: $0) }) { rows in
                panel.show(destination, rows: rows, listing: nil, password: nil, navigation: navigation)
                if self.preferences.folderHistory.first != folder.path {
                    self.changePreferences { $0.rememberFolder(folder.path) }
                }
            }
        case .archive(let url, let prefix):
            let isSameArchive = panel.listing?.archive == url
            let password = enteredPassword ?? (isSameArchive ? panel.password : nil)
            if let listing = panel.listing, isSameArchive, navigation != .refresh {
                showArchive(listing, prefix: prefix, panel: panel, password: password, navigation: navigation)
                return
            }
            let headersEncrypted = didPrompt || (isSameArchive && panel.listing?.headersEncrypted == true)
            run("Чтение архива…", archive: url, attemptedPassword: password, retry: { newPassword in
                self.navigate(destination, in: panel, navigation: navigation,
                              enteredPassword: newPassword, didPrompt: true)
            }, job: { control in
                try ArchiveEngine.read(url, password: password, headersEncrypted: headersEncrypted, control: control)
            }) { listing in
                self.showArchive(listing, prefix: prefix, panel: panel, password: password, navigation: navigation)
            }
        }
    }

    /// Проверяет внутренний путь архива и отображает соответствующие строки панели.
    private func showArchive(_ listing: ArchiveListing, prefix: String, panel: BrowserPanel,
                             password: String?, navigation: BrowserPanel.Navigation) {
        guard prefix.isEmpty || listing.entries.contains(where: {
            ($0.path == prefix && $0.isDirectory) || $0.path.hasPrefix(prefix + "/")
        }) else {
            showProblem(ArchiveError("Папка не найдена в архиве.", detail: prefix))
            return
        }
        panel.show(.archive(listing.archive, prefix), rows: FileRow.archive(listing, prefix: prefix, flat: panel.flat),
                   listing: listing, password: password, navigation: navigation)
        if nestedParents[listing.archive] == nil { remember(listing.archive) }
    }

    /// Разбирает адрес локального объекта или путь вида архив::/папка.
    func openPath(_ input: String, in panel: BrowserPanel) {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let delimiter = text.range(of: "::/") {
            let file = String(text[..<delimiter.lowerBound])
            let prefix = String(text[delimiter.upperBound...]).split(separator: "/").joined(separator: "/")
            navigate(.archive(resolve(file, in: panel), prefix), in: panel)
            return
        }
        let url = resolve(text, in: panel)
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) else {
            showProblem(ArchiveError("Путь не найден.", detail: url.path))
            return
        }
        navigate(directory.boolValue ? .folder(url) : .archive(url, ""), in: panel)
    }

    /// Разрешает домашний, абсолютный или относительный путь относительно текущей папки.
    private func resolve(_ path: String, in panel: BrowserPanel) -> URL {
        let expanded = NSString(string: path).expandingTildeInPath
        if expanded.hasPrefix("/") { return URL(fileURLWithPath: expanded).standardizedFileURL }
        return localFolder(panel).appendingPathComponent(expanded).standardizedFileURL
    }

    /// Возвращает панель к предыдущему адресу из её истории.
    func goBack(_ panel: BrowserPanel) {
        if let target = panel.back.last { navigate(target, in: panel, navigation: .back) }
    }

    /// Переходит по адресу, сохранённому для перехода вперёд.
    func goForward(_ panel: BrowserPanel) {
        if let target = panel.forward.last { navigate(target, in: panel, navigation: .forward) }
    }

    /// Поднимается на один уровень относительно текущего расположения панели.
    func goUp(_ panel: BrowserPanel) {
        if let target = parent(of: panel.location) { navigate(target, in: panel) }
    }

    /// Возвращает родителя локальной папки или архива, учитывая внешний архив для вложенной записи.
    func parent(of location: BrowserLocation) -> BrowserLocation? {
        if location.isArchive && location.prefix.isEmpty, let outer = nestedParents[location.url] { return outer }
        return location.parent
    }

    /// Проверяет, поддерживает ли панель редактирование текущего архива или локальных объектов.
    func writable(_ panel: BrowserPanel) -> Bool {
        guard let listing = panel.listing else { return true }
        return listing.canModify && nestedParents[listing.archive] == nil
    }

    /// Заново читает текущее расположение панели без добавления нового адреса в историю.
    func refresh(_ panel: BrowserPanel) {
        navigate(panel.location, in: panel, navigation: .refresh)
    }

    /// Открывает папку или архив и показывает предпросмотр для обычного файла.
    func openRow(_ row: FileRow, in panel: BrowserPanel) {
        guard !busy else { return }
        if let local = row.localURL {
            if row.isDirectory {
                navigate(.folder(local), in: panel)
            } else if row.isArchive {
                navigate(.archive(local, ""), in: panel)
            } else {
                preview(row, in: panel)
            }
        } else if row.isDirectory {
            navigate(.archive(panel.location.url, row.path), in: panel)
        } else if row.isArchive {
            openAsArchive(row, in: panel)
        } else {
            preview(row, in: panel)
        }
    }

    /// Открывает файл как архив, при необходимости создавая временную копию вложенной записи.
    func openAsArchive(_ row: FileRow, in panel: BrowserPanel, password override: String? = nil) {
        if let file = row.localURL {
            navigate(.archive(file, ""), in: panel)
            return
        }
        guard let listing = panel.listing else { return }
        let location = panel.location
        let password = override ?? panel.password
        run("Открытие вложенного архива…", archive: listing.archive, attemptedPassword: password, retry: {
            self.openAsArchive(row, in: panel, password: $0)
        }, job: {
            try ArchiveEngine.materialize(listing, path: row.path, password: password, control: $0)
        }) { file in
            self.keepLease(file)
            self.nestedParents[file] = location
            self.navigate(.archive(file, ""), in: panel)
        }
    }

    /// Определяет доступность команды по текущему состоянию, расположению и выделению.
    func supported(_ action: BrowserAction, panel: BrowserPanel, selection: [FileRow]? = nil) -> Bool {
        guard !busy else { return false }
        let items = selection ?? panel.selected
        switch action {
        case .add: return writable(panel)
        case .extract, .test: return panel.listing != nil || !items.isEmpty && items.allSatisfy(\.isArchive)
        case .copy: return !items.isEmpty
        case .move: return !panel.location.isArchive && !items.isEmpty
        case .delete: return !items.isEmpty && writable(panel)
        case .info: return true
        }
    }

    /// Активирует целевую панель и запускает команду для её выделения.
    func perform(_ action: BrowserAction, in panel: BrowserPanel? = nil, selection: [FileRow]? = nil) {
        let panel = panel ?? active
        let items = selection ?? panel.selected
        guard supported(action, panel: panel, selection: items) else { return }
        activate(panel)
        switch action {
        case .add: add(items, in: panel)
        case .extract: promptExtract(items, in: panel)
        case .test: test(items, in: panel)
        case .copy:
            if split && other.listing != nil && writable(other) && other.location.url != panel.location.url {
                copyToArchive(items, from: panel, to: other)
            } else if panel.location.isArchive { promptExtract(items, in: panel) }
            else { promptTransfer(items, in: panel, move: false) }
        case .move: promptTransfer(items, in: panel, move: true)
        case .delete: promptDelete(items, in: panel)
        case .info: showInfo(items, in: panel)
        }
    }

    /// Открывает создание архива для выделенных файлов или запрашивает исходники для добавления.
    private func add(_ items: [FileRow], in panel: BrowserPanel) {
        if !items.isEmpty, !panel.location.isArchive {
            createRequest(items.compactMap(\.localURL), in: panel)
        } else {
            choose(title: "Добавить в архив", initial: localFolder(panel), files: true,
                   directories: true, multiple: true) { urls in
                if panel.location.isArchive { self.addToArchive(urls, in: panel) }
                else { self.createRequest(urls, in: panel) }
            }
        }
    }

    /// Направляет перетаскиваемые файлы на открытие, создание или обновление архива.
    func acceptDrop(_ urls: [URL], in panel: BrowserPanel) -> Bool {
        guard !busy, !urls.isEmpty, urls.allSatisfy(\.isFileURL) else { return false }
        activate(panel)
        if panel.location.isArchive {
            guard writable(panel) else { return false }
            addToArchive(urls, in: panel)
        } else if urls.count == 1, let archive = urls.first, ArchiveEngine.isArchive(archive),
                  (try? archive.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true {
            openArchive(archive)
        } else {
            createRequest(urls, in: panel)
        }
        return true
    }

    /// Находит общий родительский каталог выбранных исходников.
    private func inputFolder(_ urls: [URL]) throws -> URL {
        guard let first = urls.first else { throw ArchiveError("Выберите файлы для архива.") }
        var folder = first.deletingLastPathComponent()
        while folder.path != "/" && !urls.allSatisfy({ $0.path.hasPrefix(folder.path + "/") }) {
            folder = folder.deletingLastPathComponent()
        }
        return folder
    }

    /// Возвращает относительные имена исходников, исключая повторный выбор уже включённых потомков.
    private func names(in folder: URL, files: [URL]) -> [String] {
        let prefix = folder.path == "/" ? "/" : folder.path + "/"
        var result: [URL] = []
        var covered = Set<String>()
        let ordered = files.sorted { $0.path.count == $1.path.count ? $0.path < $1.path : $0.path.count < $1.path.count }
        for file in ordered {
            var parent = file.deletingLastPathComponent()
            var nested = false
            while parent.path != "/", parent.path != folder.path {
                if covered.contains(parent.path) { nested = true; break }
                parent = parent.deletingLastPathComponent()
            }
            if nested || result.last == file { continue }
            result.append(file)
            if (try? file.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { covered.insert(file.path) }
        }
        return result.map { String($0.path.dropFirst(prefix.count)) }
    }

    /// Показывает диалог создания архива с параметрами, рассчитанными по выделению.
    private func createRequest(_ urls: [URL], in panel: BrowserPanel) {
        do { dialog = .create(try creationRequest(urls, in: panel)) }
        catch { showProblem(error) }
    }

    /// Формирует исходный каталог, относительные пути и название для диалога создания.
    private func creationRequest(_ urls: [URL], in panel: BrowserPanel) throws -> CreateRequest {
        let folder = try inputFolder(urls)
        let initial = urls.count == 1
            ? urls[0].deletingPathExtension().lastPathComponent
            : folder.lastPathComponent
        return .init(source: folder, names: names(in: folder, files: urls),
                     initialName: initial.isEmpty ? "Архив" : initial, initialDestination: folder, panel: panel)
    }

    /// Запускает создание файла с выбранными параметрами и открывает его содержимое после сборки.
    func create(_ request: CreateRequest, name: String, destination: URL, options: ArchiveCreationOptions,
                password: String) {
        let suffix = "." + options.outputExtension
        let filename = name.lowercased().hasSuffix(suffix) ? name : name + suffix
        let output = destination.appendingPathComponent(filename)
        dialog = nil
        run("Создание архива…", progressFor: filename, job: {
            try ArchiveEngine.create(source: request.source, names: request.names, output: output,
                                     options: options, password: password, control: $0)
        }) { archive in
            if options.selfExtracting {
                self.refreshVisibleFolders()
                self.notice = "Самораспаковывающийся файл создан: \(archive.lastPathComponent)"
                return
            }
            self.navigate(.archive(archive, ""), in: request.panel,
                          enteredPassword: password.isEmpty ? nil : password,
                          didPrompt: options.hideNames && !password.isEmpty && options.format == .sevenZip)
        }
    }

    /// Запрашивает исходники для обновления и подтверждение замены набора при синхронизации.
    func chooseArchiveUpdate(_ mode: ArchiveUpdateMode) {
        let panel = active
        guard panel.listing != nil, writable(panel) else { return }
        choose(title: mode.rawValue, initial: localFolder(panel), files: true, directories: true, multiple: true) { urls in
            if mode == .synchronize {
                self.dialog = .confirm(.init(detail: "Синхронизация удаляет записи архива, которых нет среди выбранных файлов.",
                                             title: "Синхронизировать архив?", button: "Синхронизировать") {
                    self.addToArchive(urls, in: panel, mode: mode)
                })
            } else { self.addToArchive(urls, in: panel, mode: mode) }
        }
    }

    /// Запускает обновление архива в выбранном режиме и передаёт новый индекс обеим панелям.
    private func addToArchive(_ urls: [URL], in panel: BrowserPanel, mode: ArchiveUpdateMode = .add,
                              password override: String? = nil) {
        guard let listing = panel.listing, writable(panel) else { return }
        do {
            let source = try inputFolder(urls)
            let names = names(in: source, files: urls)
            let prefix = panel.location.prefix
            let password = override ?? panel.password
            run("Добавление в архив…", archive: listing.archive, attemptedPassword: password,
                progressFor: listing.archive.lastPathComponent, retry: {
                self.addToArchive(urls, in: panel, mode: mode, password: $0)
            }, job: { control in
                try ArchiveEngine.add(source: source, names: names, listing: listing, prefix: prefix,
                                      password: password, mode: mode, control: control)
            }) { updated in
                self.updatePanels(updated, password: password)
                self.notice = "Файлы добавлены"
            }
        } catch { showProblem(error) }
    }

    /// Добавляет файлы в архив соседней панели, извлекая исходные архивные записи во временную папку.
    private func copyToArchive(_ rows: [FileRow], from panel: BrowserPanel, to target: BrowserPanel) {
        if panel.listing == nil {
            addToArchive(rows.compactMap(\.localURL), in: target)
            return
        }
        guard let source = panel.listing, let destination = target.listing else { return }
        let sourcePassword = panel.password
        let destinationPassword = target.password
        if source.encrypted && sourcePassword == nil {
            dialog = .password(.init(archive: source.archive, retry: false) {
                panel.cachePassword($0)
                self.copyToArchive(rows, from: panel, to: target)
            })
            return
        }
        if destination.encrypted && destinationPassword == nil {
            dialog = .password(.init(archive: destination.archive, retry: false) {
                target.cachePassword($0)
                self.copyToArchive(rows, from: panel, to: target)
            })
            return
        }
        let sourcePrefix = panel.location.prefix
        let targetPrefix = target.location.prefix
        run("Копирование в архив…", progressFor: destination.archive.lastPathComponent, job: { control in
            try ArchiveEngine.withJob { work in
                _ = try ArchiveEngine.extract(source, paths: rows.map(\.path), to: work, policy: .skip,
                                              password: sourcePassword, control: control)
                let folder = sourcePrefix.isEmpty ? work : work.appendingPathComponent(sourcePrefix)
                let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
                return try ArchiveEngine.add(source: folder, names: names, listing: destination, prefix: targetPrefix,
                                             password: destinationPassword, control: control)
            }
        }) {
            self.updatePanels($0, password: destinationPassword)
            self.notice = "Файлы скопированы в архив"
        }
    }

    /// Готовит диалог извлечения всего архива, записей или группы архивов.
    private func promptExtract(_ items: [FileRow], in panel: BrowserPanel) {
        guard let archive = panel.listing?.archive ?? items.first?.localURL else { return }
        let initial = targetFolder(panel) ?? archive.deletingLastPathComponent()
        dialog = .extract(.init(archive: archive, selected: panel.location.isArchive ? items : [],
                                initialDestination: initial, panel: panel,
                                remaining: panel.location.isArchive ? [] : items.dropFirst().compactMap(\.localURL)))
    }

    /// Запускает распаковку с выбранными параметрами и переходит к следующему архиву из очереди.
    func extract(_ request: ExtractRequest, destination: URL, onlySelection: Bool, policy: ConflictPolicy,
                 pathMode: ArchivePathMode = .full, eliminateRoot: Bool = false, restoreLinks: Bool = false,
                 password override: String? = nil) {
        dialog = nil
        let archive = request.archive
        let password = override ?? request.panel.password
        let paths = onlySelection ? request.selected.map(\.path) : []
        let listing = request.panel.listing.flatMap { $0.archive == archive ? $0 : nil }
        run("Распаковка архива…", archive: archive, attemptedPassword: password, progressFor: archive.lastPathComponent, retry: {
            self.extract(request, destination: destination, onlySelection: onlySelection, policy: policy,
                         pathMode: pathMode, eliminateRoot: eliminateRoot, restoreLinks: restoreLinks, password: $0)
        }, job: { control in
            let index = try listing ?? ArchiveEngine.read(archive, password: password, control: control)
            return try ArchiveEngine.extract(index, paths: paths, to: destination, policy: policy,
                                             pathMode: pathMode, eliminateRoot: eliminateRoot, restoreLinks: restoreLinks,
                                             password: password, control: control)
        }) { copied in
            self.refreshVisibleFolders()
            self.notice = copied == 0 ? "Новые файлы не извлечены" : "Извлечение завершено"
            if let next = request.remaining.first {
                self.extract(.init(archive: next, selected: [], initialDestination: destination, panel: request.panel,
                                   remaining: Array(request.remaining.dropFirst())), destination: destination,
                             onlySelection: false, policy: policy, pathMode: pathMode,
                             eliminateRoot: eliminateRoot, restoreLinks: restoreLinks)
            }
        }
    }

    /// Определяет открытый или выделенные архивы для проверки целостности.
    private func test(_ items: [FileRow], in panel: BrowserPanel, password override: String? = nil) {
        guard let archive = panel.listing?.archive ?? items.first?.localURL else { return }
        let remaining = panel.location.isArchive ? [] : items.dropFirst().compactMap(\.localURL)
        testArchives([archive] + remaining, password: override ?? panel.password, checked: 0)
    }

    /// Проверяет архивы по очереди и запрашивает пароль только для текущего файла.
    private func testArchives(_ archives: [URL], password: String?, checked: Int) {
        guard let archive = archives.first else {
            notice = checked > 1 ? "Проверено архивов: \(checked). Ошибок нет." : "Проверено. Ошибок нет."
            return
        }
        run("Проверка архива…", archive: archive, attemptedPassword: password, retry: {
            self.testArchives(archives, password: $0, checked: checked)
        }, job: { try ArchiveEngine.test(archive, password: password, control: $0) }) { _ in
            self.testArchives(Array(archives.dropFirst()), password: nil, checked: checked + 1)
        }
    }

    /// Открывает локальный файл в Quick Look или читает данные архивной записи для предпросмотра.
    func preview(_ row: FileRow, in panel: BrowserPanel, password override: String? = nil) {
        guard !busy, !row.isDirectory else { return }
        if let url = row.localURL {
            dialog = .preview(.init(title: row.name, content: .local(url)))
            return
        }
        guard let archive = panel.listing?.archive else { return }
        let password = override ?? panel.password
        run("Чтение файла из архива…", archive: archive, attemptedPassword: password, retry: {
            self.preview(row, in: panel, password: $0)
        }, job: { try ArchiveEngine.preview(archive, path: row.path, password: password, control: $0) }) { preview in
            self.dialog = .preview(.init(title: row.name, content: .archive(preview)))
        }
    }

    /// Открывает предпросмотр, если выделен ровно один объект.
    func previewSelection() {
        let panel = active
        let selection = panel.selected
        if selection.count == 1, let row = selection.first { preview(row, in: panel) }
    }

    /// Организует редактирование локального файла или рабочей копии записи в архиве.
    func editSelection(in panel: BrowserPanel? = nil, row: FileRow? = nil, password override: String? = nil) {
        let panel = panel ?? active
        guard !busy, let file = row ?? (panel.selected.count == 1 ? panel.selected.first : nil),
              !file.isDirectory else { return }
        if let url = file.localURL {
            launchEditor(url)
            return
        }
        guard let listing = panel.listing, writable(panel) else { return }
        let password = override ?? panel.password
        run("Подготовка файла для редактора…", archive: listing.archive, attemptedPassword: password, retry: {
            self.editSelection(in: panel, row: file, password: $0)
        }, job: { control -> (URL, FileVersion) in
            let version = try FileVersion(listing.archive)
            let url = try ArchiveEngine.materialize(listing, path: file.path, password: password, control: control)
            return (url, version)
        }) { url, version in
            self.keepLease(url)
            self.dialog = .editor(.init(name: file.name, file: url, listing: listing,
                                        prefix: file.path.split(separator: "/").dropLast().joined(separator: "/"),
                                        password: password, originalVersion: version))
            self.launchEditor(url)
        }
    }

    /// Запускает указанный в настройках редактор или приложение для типа файла.
    func launchEditor(_ file: URL) {
        let path = settings.editorPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let editor = path.isEmpty ? NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit")
            : URL(fileURLWithPath: path)
        if let editor {
            NSWorkspace.shared.open([file], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                if let error { Task { @MainActor in self.showProblem(error) } }
            }
        } else {
            NSWorkspace.shared.open(file)
        }
    }

    /// Проверяет версию архива и добавляет сохранённую редактором копию обратно.
    func commitEditor(_ request: EditorRequest) {
        run("Запись файла в архив…", progressFor: request.listing.archive.lastPathComponent, job: {
            guard try FileVersion(request.listing.archive) == request.originalVersion else {
                throw ArchiveError("Архив изменился после открытия файла.", detail: request.listing.archive.path)
            }
            return try ArchiveEngine.add(source: request.file.deletingLastPathComponent(), names: [request.file.lastPathComponent],
                                  listing: request.listing, prefix: request.prefix, password: request.password, control: $0)
        }) {
            self.updatePanels($0, password: request.password)
            self.notice = "Файл записан в архив"
        }
    }

    /// Защищает рабочий каталог открытого файла от очистки в текущем сеансе.
    private func keepLease(_ url: URL) {
        if let job = ArchiveEngine.jobFolder(containing: url) { leasedJobs.insert(job) }
    }

    /// Удаляет старые рабочие каталоги с учётом используемых временных копий.
    func clearTemporaryFiles() {
        let leased = leasedJobs
        run("Очистка временных файлов…", job: { try ArchiveEngine.clearOldJobs(excluding: leased, control: $0) }) {
            self.notice = "Очищено временных каталогов: \($0)"
        }
    }

    /// Проверяет, подходит ли текущее выделение для выбранного файлового инструмента.
    func supportsTool(_ tool: FileTool, rows: [FileRow]) -> Bool {
        guard !busy, !rows.isEmpty, rows.allSatisfy({ $0.localURL != nil }) else { return false }
        switch tool {
        case .hash: return true
        case .makeChecksum: return rows.allSatisfy { !$0.isDirectory }
        case .compare: return rows.count == 2 && rows.allSatisfy { !$0.isDirectory }
        case .join: return rows.count == 1 && rows.first?.localURL?.pathExtension == "001"
        case .comment, .symbolicLink: return rows.count == 1
        default: return rows.count == 1 && rows.first?.isDirectory == false
        }
    }

    /// Запускает выбранный файловый инструмент для строк панели.
    func useTool(_ tool: FileTool, rows: [FileRow]? = nil) {
        let rows = rows ?? active.selected
        guard supportsTool(tool, rows: rows) else { return }
        openTool(tool, files: rows.compactMap(\.localURL))
    }

    /// Подготавливает запрос инструмента из файлов панели или Finder.
    func openTool(_ tool: FileTool, files: [URL]) {
        guard !busy, let first = files.first else { return }
        do {
            let initialValue = tool == .comment ? try FileUtilities.comment(of: first)
                : (tool == .symbolicLink || tool == .hardLink) ? first.lastPathComponent + " (ссылка)" : ""
            let request = ToolRequest(tool: tool, items: files, initial: first.deletingLastPathComponent(),
                                      initialValue: initialValue)
            if tool == .compare || tool == .verifyChecksum {
                executeTool(request, folder: request.initial, input: "", method: .sha256)
            } else {
                dialog = .tools(request)
            }
        } catch { showProblem(error) }
    }

    /// Выполняет файловый инструмент по заданным параметрам и показывает результат пользователю.
    func executeTool(_ request: ToolRequest, folder: URL, input: String, method: HashMethod) {
        guard let first = request.items.first else { return }
        let files = request.items
        let label = request.tool.rawValue
        run(label + "…", job: { control -> String in
            switch request.tool {
            case .split:
                guard let size = ArchiveVolumeSize(input) else { throw ArchiveError("Укажите размер части.") }
                let parts = try FileUtilities.split(first, into: folder, size: size.bytes, control: control)
                return "Создано частей: \(parts.count)\n\(parts.map(\.lastPathComponent).joined(separator: "\n"))"
            case .join:
                return try FileUtilities.join(first, into: folder, control: control).path
            case .hash:
                let groups = Dictionary(grouping: files) { $0.deletingLastPathComponent() }
                return try groups.sorted { $0.key.path < $1.key.path }.map { (source, files) in
                    try ArchiveEngine.hash(source: source, names: files.map(\.lastPathComponent), method: method, control: control)
                }.joined(separator: "\n")
            case .makeChecksum:
                let output = folder.appendingPathComponent(input)
                try FileUtilities.writeChecksums(files, output: output, control: control)
                return output.path
            case .verifyChecksum:
                return try FileUtilities.verifyChecksums(first, control: control).joined(separator: "\n")
            case .compare:
                guard files.count == 2 else { throw ArchiveError("Выберите два файла.") }
                if let offset = try FileUtilities.firstDifference(first, files[1], control: control) {
                    return "Первое различие на смещении \(offset) байт."
                }
                return "Файлы совпадают побайтово."
            case .comment:
                try FileUtilities.setComment(input, for: first)
                return "Комментарий Finder сохранён."
            case .symbolicLink, .hardLink:
                let output = folder.appendingPathComponent(input)
                if request.tool == .symbolicLink {
                    try FileManager.default.createSymbolicLink(at: output, withDestinationURL: first)
                } else {
                    try FileManager.default.linkItem(at: first, to: output)
                }
                return output.path
            }
        }) { text in
            self.refreshVisibleFolders()
            self.dialog = .report(.init(title: label, text: text))
        }
    }

    /// Запускает тест производительности 7‑Zip и выводит его отчёт.
    func benchmark() {
        run("Тест производительности…", job: { try ArchiveEngine.benchmark(control: $0) }) {
            self.dialog = .report(.init(title: "Тест производительности 7‑Zip", text: $0))
        }
    }

    /// Запрашивает у macOS назначение приложения обработчиком выбранного формата.
    func setDefaultHandler(for format: ArchiveFormat) {
        guard let type = UTType(filenameExtension: format.rawValue) else { return }
        Task {
            do {
                try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type)
                notice = "Архиватор выбран для .\(format.rawValue)"
            } catch { showProblem(error) }
        }
    }

    /// Закрывает диалог и откладывает продолжение до окончания его анимации.
    func dismissDialog(then action: @escaping () -> Void) {
        afterDialog = action
        dialog = nil
    }

    /// Выполняет действие, отложенное до завершения закрытия диалога.
    func dialogDidDismiss() {
        let action = afterDialog
        afterDialog = nil
        action?()
    }

    /// Запрашивает новое имя и переименовывает объект в локальной папке или архиве.
    func rename(_ row: FileRow, in panel: BrowserPanel) {
        guard writable(panel) else { return }
        let basename = row.localURL?.lastPathComponent ?? row.path.split(separator: "/").last.map(String.init) ?? row.name
        dialog = .rename(.init(title: "Переименовать", oldName: basename) { name in
            if let url = row.localURL {
                self.run("Переименование…", job: { _ in
                    try FileManager.default.moveItem(at: url, to: url.deletingLastPathComponent().appendingPathComponent(name))
                }) { _ in self.refreshVisibleFolders() }
            } else {
                let prefix = row.path.split(separator: "/").dropLast().joined(separator: "/")
                let replacement = prefix.isEmpty ? name : "\(prefix)/\(name)"
                self.changeArchive(.rename, names: [row.path, replacement], in: panel, label: "Переименование…",
                                   done: "Объект переименован")
            }
        })
    }

    /// Открывает ввод имени и создаёт папку в текущем локальном каталоге.
    func newFolder() {
        let panel = active
        guard !panel.location.isArchive else { return }
        dialog = .rename(.init(title: "Новая папка", oldName: "") { name in
            let url = panel.location.url.appendingPathComponent(name, isDirectory: true)
            self.run("Создание папки…", job: { _ in
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            }) { _ in self.refreshVisibleFolders() }
        })
    }

    /// Открывает ввод имени и создаёт пустой файл в текущем локальном каталоге.
    func newFile() {
        let panel = active
        guard !busy, !panel.location.isArchive else { return }
        dialog = .rename(.init(title: "Новый файл", oldName: "") { name in
            let url = panel.location.url.appendingPathComponent(name)
            self.run("Создание файла…", job: { _ in
                try Data().write(to: url, options: .withoutOverwriting)
            }) { _ in self.refreshVisibleFolders() }
        })
    }

    /// Запрашивает подтверждение удаления, затем отправляет локальные файлы в Корзину или удаляет архивные записи.
    private func promptDelete(_ items: [FileRow], in panel: BrowserPanel) {
        let description = items.count == 1 ? "«\(items[0].name)»" : "Выбрано объектов: \(items.count)"
        let detail = panel.location.isArchive
            ? description + "\nОбъекты будут удалены из архива."
            : description + "\nОбъекты будут перемещены в Корзину."
        dialog = .confirm(.init(detail: detail) {
            if panel.location.isArchive {
                self.changeArchive(.delete, names: items.map(\.path), in: panel,
                                   label: "Удаление из архива…", done: "Объекты удалены из архива")
            } else {
                self.run("Перемещение в Корзину…", job: { control in
                    for item in items.compactMap(\.localURL) {
                        try control.check()
                        _ = try FileManager.default.trashItem(at: item, resultingItemURL: nil)
                    }
                }) { _ in
                    self.refreshVisibleFolders()
                    self.notice = "Объекты в Корзине"
                }
            }
        })
    }

    /// Изменяет архив с запросом пароля при необходимости и обновляет его индекс в интерфейсе.
    private func changeArchive(_ command: SevenZipCommand, names: [String], in panel: BrowserPanel, label: String,
                               done: String, password override: String? = nil) {
        guard let listing = panel.listing else { return }
        let password = override ?? panel.password
        run(label, archive: listing.archive, attemptedPassword: password, retry: {
            self.changeArchive(command, names: names, in: panel, label: label, done: done, password: $0)
        }, job: { control in
            try ArchiveEngine.change(command, listing: listing, names: names, password: password, control: control)
        }) { updated in
            self.updatePanels(updated, password: password)
            self.notice = done
        }
    }

    /// Обновляет все панели, показывающие изменённый архив, и перечитывает локальные панели.
    private func updatePanels(_ listing: ArchiveListing, password: String?) {
        for panel in [primary, secondary] where panel.listing?.archive == listing.archive {
            panel.update(listing, password: password)
        }
        for panel in [primary, secondary] where !panel.location.isArchive {
            reloadFolder(panel)
        }
    }

    /// Открывает диалог копирования или перемещения с подходящим каталогом назначения.
    private func promptTransfer(_ items: [FileRow], in panel: BrowserPanel, move: Bool) {
        let destination = targetFolder(panel) ?? localFolder(panel).deletingLastPathComponent()
        dialog = .transfer(.init(items: items, initialDestination: destination, move: move, panel: panel))
    }

    /// Проверяет пути и переносит локальные объекты с выбранным правилом конфликтов.
    func transfer(_ request: TransferRequest, to destination: URL, policy: ConflictPolicy = .ask) {
        dialog = nil
        let items = request.items.compactMap(\.localURL)
        let move = request.move
        run(move ? "Перемещение…" : "Копирование…", progressFor: destination.lastPathComponent, job: { control in
            let pairs = items.map { ($0, destination.appendingPathComponent($0.lastPathComponent)) }
            for (source, target) in pairs {
                let path = source.resolvingSymlinksInPath().path
                let destinationPath = destination.resolvingSymlinksInPath().path
                guard destinationPath != path, !destinationPath.hasPrefix(path + "/") else {
                    throw ArchiveError("Папку нельзя поместить внутрь неё самой.", detail: source.path)
                }
                guard target.resolvingSymlinksInPath().path != path else {
                    throw ArchiveError("Источник и назначение совпадают.", detail: target.path)
                }
            }
            control.progress?.begin(.savingFiles)
            for (source, _) in pairs {
                try control.check()
                _ = try ArchiveEngine.place(source, in: destination, policy: policy, move: move, control: control)
            }
        }) { _ in
            self.refreshVisibleFolders()
            self.notice = move ? "Перемещение завершено" : "Копирование завершено"
        }
    }

    /// Показывает сведения о выбранном объекте, архиве или суммарном размере группы файлов.
    func showInfo(_ items: [FileRow], in panel: BrowserPanel) {
        if items.count == 1, let item = items.first {
            var fields = [("Путь", item.path), ("Тип", item.kind)]
            if item.size != nil { fields.append(("Размер", item.sizeLabel)) }
            if item.packedSize != nil { fields.append(("Сжатый размер", item.packedLabel)) }
            if item.modified != nil { fields.append(("Изменён", item.modifiedLabel)) }
            if let crc = item.crc, !crc.isEmpty { fields.append(("CRC", crc)) }
            if let method = item.method, !method.isEmpty { fields.append(("Метод", method)) }
            if let attributes = item.attributes { fields.append(("Атрибуты", attributes)) }
            if let comment = item.comment, !comment.isEmpty { fields.append(("Комментарий", comment)) }
            if item.encrypted { fields.append(("Шифрование", "Да")) }
            dialog = .info(.init(title: item.name, subtitle: item.kind, icon: item.icon, fields: fields))
        } else if items.isEmpty, let listing = panel.listing {
            let files = listing.entries.filter { !$0.isDirectory }
            var fields = [("Путь", listing.archive.path), ("Формат", listing.type),
                          ("Файлы", String(files.count)),
                          ("Размер файлов", FileRow.formattedTotalSize(files.compactMap(\.size)))]
            if let physical = listing.properties["Physical Size"].flatMap(Int64.init) {
                fields.append(("Размер архива", FileRow.formattedSize(physical)))
            }
            if let method = listing.properties["Method"] { fields.append(("Метод", method)) }
            if let solid = listing.properties["Solid"] { fields.append(("Непрерывный", solid == "+" ? "Да" : "Нет")) }
            fields.append(("Шифрование", listing.encrypted ? "Да" : "Нет"))
            dialog = .info(.init(title: listing.archive.lastPathComponent, subtitle: "Сведения об архиве",
                                 icon: "archivebox.fill", fields: fields))
        } else {
            let shown = items.isEmpty ? panel.visibleRows(showHidden: showHidden) : items
            let fields = [("Объекты", String(shown.count)), ("Папки", String(shown.filter(\.isDirectory).count)),
                          ("Размер файлов", FileRow.formattedTotalSize(shown.compactMap(\.size)))]
            dialog = .info(.init(title: items.isEmpty ? panel.location.url.lastPathComponent : "Выбранные объекты",
                                 subtitle: panel.location.editablePath, icon: "folder.fill", fields: fields))
        }
    }

    /// Обновляет список недавних архивов и сохраняет его для следующего запуска.
    private func remember(_ archive: URL) {
        recent.removeAll { $0.path == archive.path }
        recent.insert(archive, at: 0)
        recent = Array(recent.prefix(6))
        if let data = try? JSONEncoder().encode(recent.map(\.path)) {
            try? FileManager.default.createDirectory(at: ArchiveEngine.temporaryRoot, withIntermediateDirectories: true)
            try? data.write(to: historyFile, options: .atomic)
        }
    }

    /// Возвращает локальную папку панели или каталог, содержащий открытый архив.
    private func localFolder(_ panel: BrowserPanel) -> URL {
        panel.location.isArchive ? panel.location.url.deletingLastPathComponent() : panel.location.url
    }

    /// Возвращает локальный каталог соседней панели, если двухпанельный режим активен.
    private func targetFolder(_ panel: BrowserPanel) -> URL? {
        guard split else { return nil }
        let alternate = panel.id == primary.id ? secondary : primary
        guard case .folder(let url) = alternate.location else { return nil }
        return url
    }

    /// Перечитывает открытые локальные каталоги в обеих панелях.
    private func refreshVisibleFolders() {
        for panel in (split ? [primary, secondary] : [primary]) where !panel.location.isArchive {
            reloadFolder(panel)
        }
    }

    /// Загружает строки локальной панели и обновляет их только для актуального расположения.
    private func reloadFolder(_ panel: BrowserPanel) {
        let destination = panel.location
        let flat = panel.flat
        Task {
            let rows = try? await Task.detached {
                try FileRow.directory(destination.url, flat: flat, control: OperationControl())
            }.value
            guard let rows, panel.location == destination, panel.flat == flat else { return }
            panel.show(destination, rows: rows, listing: nil, password: nil, navigation: .refresh)
        }
    }

    /// Отменяет текущую работу и освобождает ожидание в диалоге конфликта.
    func cancel() {
        control?.cancel()
        archiveOperation?.conflicts.cancel()
    }

    /// Передаёт текущей операции запрос паузы или продолжения.
    func togglePause() { control?.togglePause() }

    /// Сворачивает окно прогресса, сохраняя состояние операции в строке состояния.
    func backgroundProgress() {
        guard let request = archiveOperation, request.conflicts.pending == nil else { return }
        request.hasAppeared = false
        dialog = nil
    }

    /// Открывает прогресс фоновой операции, когда интерфейс готов показать диалог.
    func revealProgress() {
        guard let request = archiveOperation, dialog == nil else { return }
        dialog = .progress(request)
    }

    /// Преобразует ошибку и доступные подробности в состояние окна ошибки.
    private func showProblem(_ error: Error) {
        let detail = (error as? ArchiveError)?.detail
        problem = BrowserProblem(title: error.localizedDescription, detail: detail)
    }

    /// Запускает одну фоновую операцию с текущими настройками и связывает её с интерфейсом прогресса.
    private func run<Value: Sendable>(_ label: String, archive: URL? = nil, attemptedPassword: String? = nil,
                                      progressFor archiveName: String? = nil,
                                      retry: ((String) -> Void)? = nil,
                                      job: @escaping @Sendable (OperationControl) throws -> Value,
                                      success: @escaping (Value) -> Void) {
        guard !busy else { return }
        notice = nil
        activity = label
        let presentation = archiveName.map { ArchiveProgressRequest(title: label, archiveName: $0) }
        let resolve: (@Sendable (URL) throws -> ConflictPolicy)? = presentation.map { presentation in
            let conflicts = presentation.conflicts
            return { [weak self] url in
                try conflicts.ask(url) {
                    Task { @MainActor [weak self] in self?.revealProgress() }
                }
            }
        }
        let control = OperationControl(settings: settings, progress: presentation?.progress, resolveConflict: resolve)
        self.control = control
        archiveOperation = presentation
        if let presentation { dialog = .progress(presentation) }
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try job(control) } }.value
            let finalize = {
                self.finishOperation(result, archive: archive, attemptedPassword: attemptedPassword,
                                     retry: retry, success: success)
            }
            if let presentation, case .progress(let current) = dialog, current.id == presentation.id {
                if case .success = result { presentation.progress.begin(.complete) }
                if presentation.hasAppeared {
                    dismissDialog(then: finalize)
                    return
                }
                dialog = nil
            }
            finalize()
        }
    }

    /// Сбрасывает состояние операции, обрабатывает результат или запрос пароля и продолжает отложенное действие.
    private func finishOperation<Value>(_ result: Result<Value, Error>, archive: URL?, attemptedPassword: String?,
                                        retry: ((String) -> Void)?, success: (Value) -> Void) {
        control = nil
        archiveOperation = nil
        activity = nil
        switch result {
        case .success(let value):
            success(value)
        case .failure(is CancellationError):
            notice = "Операция отменена"
            refreshVisibleFolders()
        case .failure(let error):
            if let archive, let retry, (error as? ArchiveError)?.passwordRequired == true {
                dialog = .password(.init(archive: archive, retry: attemptedPassword != nil, submit: retry))
            } else {
                showProblem(error)
                refreshVisibleFolders()
            }
        }
        if let next = busyCompletion, !busy, dialog == nil {
            busyCompletion = nil
            next()
        }
    }
}
