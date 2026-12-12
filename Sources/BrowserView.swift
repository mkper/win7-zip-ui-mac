import AppKit
import SwiftUI

enum Palette {
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark ? NSColor(srgbRed: 0.34, green: 0.81, blue: 0.65, alpha: 1)
            : NSColor(srgbRed: 0.05, green: 0.42, blue: 0.34, alpha: 1)
    })
    static let button = Color(red: 0.05, green: 0.41, blue: 0.32)
    static let amber = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark ? NSColor(srgbRed: 0.98, green: 0.75, blue: 0.38, alpha: 1)
            : NSColor(srgbRed: 0.77, green: 0.48, blue: 0.15, alpha: 1)
    })
    static let window = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark ? NSColor(srgbRed: 0.11, green: 0.13, blue: 0.13, alpha: 1)
            : NSColor(srgbRed: 0.98, green: 0.99, blue: 0.98, alpha: 1)
    })
    static let sidebar = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark ? NSColor(srgbRed: 0.13, green: 0.16, blue: 0.15, alpha: 1)
            : NSColor(srgbRed: 0.94, green: 0.96, blue: 0.95, alpha: 1)
    })
    static let canvas = Color(nsColor: .textBackgroundColor)
    static let divider = Color(nsColor: .separatorColor).opacity(0.65)
    static let text = Color(nsColor: .labelColor)
    static let secondary = Color(nsColor: .secondaryLabelColor)
}

private extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
}

struct ArchiveMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9).fill(
                LinearGradient(colors: [Color(red: 0.12, green: 0.53, blue: 0.42), Palette.button],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            Image(systemName: "archivebox.fill")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white, .white.opacity(0.68))
        }
        .frame(width: 33, height: 33)
        .accessibilityHidden(true)
    }
}

struct ActionButtonStyle: ButtonStyle {
    var prominent = false
    var active = false

    /// Создаёт кнопку с учётом оформления, состояния нажатия и доступности.
    func makeBody(configuration: Configuration) -> some View {
        StyledLabel(configuration: configuration, prominent: prominent, active: active)
    }

    struct StyledLabel: View {
        let configuration: Configuration
        let prominent: Bool
        let active: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hover = false

        private var fill: Color {
            if prominent {
                return Palette.button.opacity(enabled ? (configuration.isPressed ? 0.76 : (hover ? 0.88 : 1)) : 0.42)
            }
            if active { return Palette.accent.opacity(configuration.isPressed ? 0.17 : 0.10) }
            return .primary.opacity(enabled ? (configuration.isPressed ? 0.10 : (hover ? 0.055 : 0)) : 0)
        }

        var body: some View {
            configuration.label
                .foregroundStyle(prominent ? .white : (active ? Palette.accent : (enabled ? .primary : .secondary)))
                .opacity(enabled || prominent ? 1 : 0.44)
                .background(fill, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(RoundedRectangle(cornerRadius: 7))
                .onHover { hover = $0 }
        }
    }
}

struct BrowserView: View {
    @ObservedObject var model: BrowserModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.preferences.toolbar {
                ActionStrip(model: model, panel: model.active)
                Divider()
            }
            HStack(spacing: 0) {
                if model.sidebarVisible {
                    PlacesView(model: model, panel: model.active)
                        .frame(width: 190)
                    Divider()
                }
                if model.split {
                    HSplitView {
                        BrowserPane(model: model, panel: model.primary, compact: true)
                            .frame(minWidth: 270)
                        BrowserPane(model: model, panel: model.secondary, compact: true)
                            .frame(minWidth: 270)
                    }
                } else {
                    BrowserPane(model: model, panel: model.primary, compact: false)
                }
            }
            Divider()
            StatusBar(model: model, panel: model.active)
        }
        .background(Palette.window)
        .tint(Palette.accent)
        .frame(minWidth: 790, minHeight: 470)
        .sheet(item: $model.dialog, onDismiss: model.dialogDidDismiss) { dialog in
            DialogView(model: model, dialog: dialog)
        }
        .sheet(item: $model.problem) { problem in
            ProblemView(problem: problem) { model.problem = nil }
        }
        .task {
            model.start()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { break }
                model.refreshIfEnabled()
            }
        }
        .onOpenURL { model.openArchive($0) }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ArchiveMark()
            Text("Архиватор 7z")
                .font(.system(size: 18, weight: .semibold))
                .tracking(-0.42)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: model.chooseArchive) {
                Label("Открыть архив", systemImage: "folder")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .frame(height: 31)
            }
            .buttonStyle(ActionButtonStyle())
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.divider).allowsHitTesting(false))
            .help("Открыть архив (⌘O)")
            .disabled(model.busy)
            Divider().frame(height: 19).padding(.horizontal, 3)
            Button { model.toggleSplit() } label: {
                Image(systemName: "rectangle.split.2x1")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 32, height: 31)
            }
            .buttonStyle(ActionButtonStyle(active: model.split))
            .help("Две панели (F9)")
            .accessibilityLabel("Две панели")
            Button { model.sidebarVisible.toggle() } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 32, height: 31)
            }
            .buttonStyle(ActionButtonStyle(active: model.sidebarVisible))
            .help("Боковая панель")
            .accessibilityLabel("Боковая панель")
            SettingsLink {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 32, height: 31)
            }
            .buttonStyle(ActionButtonStyle())
            .help("Настройки 7‑Zip (⌘,)")
            .accessibilityLabel("Настройки 7‑Zip")
        }
        .padding(.leading, 82)
        .padding(.trailing, 17)
        .frame(height: 57)
    }
}

private struct ActionStrip: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var panel: BrowserPanel

    var body: some View {
        HStack(spacing: 7) {
            ForEach(BrowserAction.allCases) { action in
                if action == .copy || action == .info {
                    Divider().frame(height: 20).padding(.horizontal, 2)
                }
                Button { model.perform(action) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: action.icon)
                            .font(.system(size: model.preferences.largeButtons ? 19 : 14, weight: .medium))
                            .foregroundStyle(action == .add ? .white : Palette.accent)
                        if model.preferences.toolbarLabels {
                            Text(action.label)
                                .font(.system(size: 12, weight: action == .add ? .semibold : .medium))
                        }
                    }
                    .padding(.horizontal, action == .add ? 13 : 8)
                    .frame(height: model.preferences.largeButtons ? 42 : 34)
                    .fixedSize()
                }
                .buttonStyle(ActionButtonStyle(prominent: action == .add))
                .help("\(action.label) (\(action.shortcut))")
                .accessibilityLabel(action.label)
                .disabled(!model.supported(action, panel: panel))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 17)
        .frame(height: model.preferences.largeButtons ? 59 : 53)
        .background(Palette.canvas.opacity(0.63))
    }
}

private struct Place: Identifiable {
    let title: String
    let icon: String
    let url: URL

    var id: String { url.path }
}

private struct PlacesView: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var panel: BrowserPanel

    private var places: [Place] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            Place(title: "Домашняя папка", icon: "house", url: home),
            Place(title: "Рабочий стол", icon: "desktopcomputer", url: home.appendingPathComponent("Desktop")),
            Place(title: "Документы", icon: "doc.text", url: home.appendingPathComponent("Documents")),
            Place(title: "Загрузки", icon: "arrow.down.circle", url: home.appendingPathComponent("Downloads")),
            Place(title: "Диск", icon: "internaldrive", url: URL(fileURLWithPath: "/"))
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle("Места")
                    ForEach(places) { place in
                        entry(place.title, icon: place.icon, selected: panel.location == .folder(place.url)) {
                            model.navigate(.folder(place.url), in: panel)
                        }
                    }
                    entry("Другая папка…", icon: "ellipsis", selected: false, action: model.chooseDirectory)

                    if !model.preferences.favorites.isEmpty {
                        sectionTitle("Избранное").padding(.top, 12)
                        ForEach(model.preferences.favorites, id: \.self) { path in
                            let url = URL(fileURLWithPath: path)
                            entry(url.lastPathComponent.isEmpty ? path : url.lastPathComponent, icon: "star",
                                  selected: panel.location == .folder(url)) { model.openFolder(path) }
                                .help(path)
                                .contextMenu {
                                    Button("Убрать из избранного") {
                                        model.changePreferences { $0.favorites.removeAll { $0 == path } }
                                    }
                                }
                        }
                    }
                    if !model.recent.isEmpty {
                        Rectangle().fill(Palette.divider).frame(height: 1)
                            .padding(.vertical, 11).padding(.horizontal, 5)
                        sectionTitle("Недавние архивы")
                        ForEach(model.recent, id: \.path) { url in
                            entry(url.lastPathComponent, icon: "archivebox",
                                  selected: panel.location.isArchive && panel.location.url == url) {
                                model.openArchive(url)
                            }
                            .help(url.path)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 16)
            }
            Spacer(minLength: 0)
        }
        .background(Palette.sidebar)
    }

    /// Формирует заголовок группы элементов боковой панели.
    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.9)
            .foregroundStyle(Palette.secondary)
            .padding(.horizontal, 9)
            .padding(.bottom, 5)
            .accessibilityAddTraits(.isHeader)
    }

    /// Показывает кнопку места или закладки и отображает текущее выделение.
    private func entry(_ caption: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(selected ? Palette.accent : Palette.secondary)
                    .frame(width: 19)
                Text(caption)
                    .font(.system(size: 12, weight: selected ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
        }
        .buttonStyle(ActionButtonStyle(active: selected))
        .disabled(model.busy)
    }
}

private struct BrowserPane: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var panel: BrowserPanel
    let compact: Bool
    @State private var editPath = false
    @State private var pathText = ""
    @State private var compactSearch = false
    @State private var dropTarget = false
    @FocusState private var focus: Field?
    private enum Field { case path, search }

    private var active: Bool { model.activeID == panel.id }

    private struct Crumb: Identifiable {
        let icon: String?
        let title: String
        let location: BrowserLocation
        var id: String { location.editablePath }
    }

    private var crumbs: [Crumb] {
        let location = panel.location
        let url = location.url
        let parentLocation = model.parent(of: location.prefix.isEmpty ? location : .archive(url, ""))
        let parent = parentLocation?.url ?? url.deletingLastPathComponent()
        let home = FileManager.default.homeDirectoryForCurrentUser
        let title = url == home ? "Домашняя папка" : (url.path == "/" ? "Диск" : url.lastPathComponent)
        var result: [Crumb] = []
        if let parentLocation, !compact {
            let parentTitle = parent == home ? "Домашняя папка" : (parent.path == "/" ? "Диск" : parent.lastPathComponent)
            result.append(.init(icon: parentLocation.isArchive ? "archivebox" : (parent == home ? "house" : "folder"),
                                title: parentTitle, location: parentLocation))
        }
        if location.isArchive {
            result.append(.init(icon: "archivebox", title: title, location: .archive(url, "")))
            var path: [Substring] = []
            for component in location.prefix.split(separator: "/") {
                path.append(component)
                result.append(.init(icon: nil, title: String(component), location: .archive(url, path.joined(separator: "/"))))
            }
        } else {
            result.append(.init(icon: url == home ? "house" : "folder", title: title, location: location))
        }
        return Array(result.suffix(compact ? 2 : 4))
    }

    var body: some View {
        let rows = panel.visibleRows(showHidden: model.showHidden)
        VStack(spacing: 0) {
            navigationBar
            if compact && compactSearch {
                searchField.padding(.horizontal, 11).padding(.bottom, 7)
            }
            Divider()
            workspaceHeading
            Divider()
            fileArea(rows)
                .overlay {
                    if rows.isEmpty && !model.busy {
                        let filtering = !panel.search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        empty(filtering: filtering)
                    }
                }
        }
        .background(Palette.canvas)
        .overlay {
            if dropTarget || (compact && active) {
                RoundedRectangle(cornerRadius: 1).strokeBorder(Palette.accent.opacity(dropTarget ? 0.85 : 0.45),
                                                                lineWidth: dropTarget ? 2 : 1)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.acceptDrop(urls, in: panel)
        } isTargeted: {
            dropTarget = $0
        }
        .onChange(of: model.pathFocus) { _, _ in if active { beginEditingPath() } }
        .onChange(of: model.searchFocus) { _, _ in
            if active {
                compactSearch = true
                focus = .search
            }
        }
        .onChange(of: panel.location) { _, _ in
            editPath = false
            if focus == .path { focus = nil }
        }
    }

    private var navigationBar: some View {
        HStack(spacing: 5) {
            navButton("chevron.left", "Назад", enabled: !panel.back.isEmpty) { model.goBack(panel) }
            if !compact {
                navButton("chevron.right", "Вперёд", enabled: !panel.forward.isEmpty) { model.goForward(panel) }
            }
            navButton("arrow.up", "Уровень выше", enabled: model.parent(of: panel.location) != nil) { model.goUp(panel) }
            if !compact {
                navButton("arrow.clockwise", "Обновить", enabled: true) { model.refresh(panel) }
            }
            locationBar.padding(.leading, 3)
            if compact {
                navButton("magnifyingglass", "Фильтр по имени", enabled: true) {
                    compactSearch.toggle()
                    if compactSearch {
                        focus = .search
                    } else {
                        panel.search = ""
                        focus = nil
                    }
                }
            } else {
                searchField.frame(width: 178).padding(.leading, 4)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 49)
        .background(Palette.window)
        .simultaneousGesture(TapGesture().onEnded { model.activate(panel) })
    }

    /// Создаёт кнопку навигации с подсказкой и состоянием доступности.
    private func navButton(_ icon: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            model.activate(panel)
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 25, height: 29)
        }
        .buttonStyle(ActionButtonStyle())
        .help(label)
        .accessibilityLabel(label)
        .disabled(!enabled || model.busy)
    }

    private var locationBar: some View {
        HStack(spacing: 2) {
            if editPath {
                TextField("Путь к папке или архиву", text: $pathText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .focused($focus, equals: .path)
                    .padding(.horizontal, 7)
                    .onSubmit {
                        model.openPath(pathText, in: panel)
                        editPath = false
                        focus = nil
                    }
                    .onExitCommand {
                        editPath = false
                        focus = nil
                    }
            } else {
                ForEach(crumbs) { crumb in
                    if crumb.id != crumbs.first?.id {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(Palette.secondary)
                    }
                    Button {
                        model.activate(panel)
                        if crumb.location == panel.location { beginEditingPath() }
                        else { model.navigate(crumb.location, in: panel) }
                    } label: {
                        HStack(spacing: 5) {
                            if let icon = crumb.icon {
                                Image(systemName: icon)
                                    .foregroundStyle(crumb.location == panel.location ? Palette.accent : Palette.secondary)
                            }
                            Text(crumb.title)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .font(.system(size: 11, weight: crumb.location == panel.location ? .semibold : .medium))
                        .padding(.horizontal, 5)
                        .frame(height: 24)
                    }
                    .buttonStyle(ActionButtonStyle())
                    .help(crumb.location.editablePath)
                }
                Spacer(minLength: 0)
                Button(action: beginEditingPath) {
                    Image(systemName: "pencil")
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(ActionButtonStyle())
                .help("Изменить путь (⌘L)")
                .accessibilityLabel("Изменить путь")
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 30)
        .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(editPath ? Palette.accent : Palette.divider).allowsHitTesting(false))
        .disabled(model.busy)
    }

    /// Переключает адресную строку в режим редактирования и заполняет текущий путь.
    private func beginEditingPath() {
        model.activate(panel)
        pathText = panel.location.editablePath
        editPath = true
        DispatchQueue.main.async { focus = .path }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondary)
                .font(.system(size: 11, weight: .semibold))
            TextField("Фильтр по имени", text: $panel.search)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .focused($focus, equals: .search)
                .onExitCommand {
                    panel.search = ""
                    focus = nil
                }
            if !panel.search.isEmpty {
                Button {
                    panel.search = ""
                } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 11)) }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.secondary)
                .accessibilityLabel("Очистить фильтр")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.divider).allowsHitTesting(false))
        .onChange(of: panel.search) { _, _ in
            let visible = panel.visibleRows(showHidden: model.showHidden)
            panel.selection.formIntersection(visible.map(\.id))
        }
    }

    private var workspaceHeading: some View {
        let location = panel.location
        let url = location.url
        let home = FileManager.default.homeDirectoryForCurrentUser
        let title = location.prefix.split(separator: "/").last.map(String.init)
            ?? (url == home ? "Домашняя папка" : (url.path == "/" ? "Диск" : url.lastPathComponent))
        return HStack(spacing: 10) {
            Image(systemName: location.isArchive ? "archivebox.fill" : "folder.fill")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Palette.accent)
                .frame(width: 32, height: 32)
                .background(Palette.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
            Text(title)
                .font(.system(size: compact ? 16 : 19, weight: .semibold))
                .tracking(-0.35)
                .lineLimit(1)
                .truncationMode(.middle)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let listing = panel.listing {
                if listing.encrypted {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.accent)
                        .help("Архив зашифрован")
                        .accessibilityLabel("Архив зашифрован")
                }
                Text(listing.type == "7z" ? "7z" : listing.type.uppercased())
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Palette.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 4))
                    .help("Формат архива")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 56)
        .contentShape(Rectangle())
        .onTapGesture { model.activate(panel) }
    }

    /// Выбирает сетку значков или табличное представление файлов.
    @ViewBuilder
    private func fileArea(_ rows: [FileRow]) -> some View {
        switch model.preferences.viewMode {
        case .details, .list: table(rows)
        case .smallIcons: iconGrid(rows, large: false)
        case .largeIcons: iconGrid(rows, large: true)
        }
    }

    /// Строит сетку файлов с заданным размером значков и поддержкой выделения.
    private func iconGrid(_ rows: [FileRow], large: Bool) -> some View {
        let width: CGFloat = large ? 110 : 146
        return ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: 8)], spacing: 8) {
                ForEach(rows) { row in
                    let selected = panel.selection.contains(row.id)
                    Group {
                        if large {
                            VStack(spacing: 7) {
                                Image(systemName: row.icon).font(.system(size: 27))
                                    .foregroundStyle(row.isDirectory ? Palette.amber : Palette.accent)
                                Text(row.name).font(.system(size: 11)).lineLimit(2).multilineTextAlignment(.center)
                            }
                        } else {
                            nameCell(row)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: large ? 76 : 30)
                    .padding(.horizontal, 5)
                    .background(selected ? Palette.accent.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { model.activate(panel); model.openRow(row, in: panel) }
                    .onTapGesture {
                        model.activate(panel)
                        if NSEvent.modifierFlags.contains(.command) {
                            if selected { panel.selection.remove(row.id) } else { panel.selection.insert(row.id) }
                        } else { panel.selection = [row.id] }
                    }
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                    .contextMenu { menu(for: selected ? panel.selected : [row]) }
                }
            }
            .padding(10)
        }
        .focusable()
        .onKeyPress(.return) {
            guard panel.selected.count == 1, let file = panel.selected.first else { return .ignored }
            model.openRow(file, in: panel)
            return .handled
        }
    }

    /// Формирует сортируемые колонки для локального каталога или архива.
    private func table(_ rows: [FileRow]) -> some View {
        Table(rows, selection: $panel.selection, sortOrder: $panel.sort) {
            TableColumn("Имя", value: \.name) { row in
                nameCell(row)
            }
            .width(min: compact ? 110 : 150, ideal: compact ? 190 : 300)
            if model.preferences.viewMode == .details {
                TableColumn("Размер", value: \.sizeOrder) { row in
                    numeric(row.sizeLabel)
                }
                .width(min: 72, ideal: 92, max: 160)
            }
            if model.preferences.viewMode == .details && panel.location.isArchive && !compact {
                TableColumn("Сжатый размер", value: \.packedOrder) { row in
                    numeric(row.packedLabel)
                }
                .width(min: 110, ideal: 117, max: 170)
            }
            if model.preferences.viewMode == .details {
                TableColumn("Изменён", value: \.modifiedOrder) { row in
                    Text(row.modifiedLabel).monospacedDigit().lineLimit(1)
                }
                .width(min: 101, ideal: compact ? 114 : 134, max: 190)
            }
            if model.preferences.viewMode == .details && !compact {
                TableColumn("Тип", value: \.kind) { row in
                    Text(row.kind).lineLimit(1)
                }
                .width(min: 67, ideal: 91, max: 180)
            }
            if model.preferences.viewMode == .details && panel.location.isArchive && !compact {
                TableColumn("CRC", value: \.crcOrder) { row in
                    Text(row.crc.flatMap { $0.isEmpty ? nil : $0 } ?? "—")
                        .font(.system(size: 11, design: .monospaced))
                }
                .width(min: 68, ideal: 74, max: 105)
            }
        }
        .font(.system(size: 12))
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: FileRow.ID.self) { selection in
            menu(for: rows.filter { selection.contains($0.id) })
        } primaryAction: { selection in
            model.activate(panel)
            if selection.count == 1, let row = rows.first(where: { selection.contains($0.id) }) {
                model.openRow(row, in: panel)
            }
        }
        .onChange(of: panel.selection) { _, selection in
            if !selection.isEmpty { model.activate(panel) }
        }
        .simultaneousGesture(TapGesture().onEnded { model.activate(panel) })
    }

    /// Оформляет числовое значение моноширинными цифрами в ячейке таблицы.
    private func numeric(_ value: String) -> some View {
        Text(value)
            .monospacedDigit()
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    /// Отображает имя и значок файла в строке и связывает её с действиями пользователя.
    @ViewBuilder
    private func nameCell(_ row: FileRow) -> some View {
        let cell = HStack(spacing: 8) {
            Image(systemName: row.icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(row.isDirectory ? Palette.amber : (row.isArchive ? Palette.accent : Palette.secondary))
                .frame(width: 17)
                .accessibilityHidden(true)
            Text(row.name)
                .fontWeight(row.isDirectory || row.isArchive ? .medium : .regular)
                .lineLimit(1)
                .truncationMode(.middle)
            if row.encrypted {
                Image(systemName: "lock")
                    .font(.system(size: 9))
                    .accessibilityLabel("Зашифрован")
            }
        }
        .padding(.vertical, 4)
        .help(row.name)
        if let url = row.localURL {
            cell.onDrag { NSItemProvider(object: url as NSURL) }
        } else {
            cell
        }
    }

    /// Строит контекстное меню команд для указанных строк.
    @ViewBuilder
    private func menu(for rows: [FileRow]) -> some View {
        if let row = rows.first, rows.count == 1 {
            Button("Открыть") { model.openRow(row, in: panel) }
            if !row.isDirectory {
                Button("Открыть как архив") { model.openAsArchive(row, in: panel) }
                Button("Просмотреть файл") { model.preview(row, in: panel) }
                if model.writable(panel) { Button("Редактировать…") { model.editSelection(in: panel, row: row) } }
            }
            if !row.isDirectory, let url = row.localURL {
                Button("Открыть в программе") { NSWorkspace.shared.open(url) }
            }
            if let url = row.localURL {
                Button("Показать в Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            if model.writable(panel) {
                Button("Переименовать…") { model.rename(row, in: panel) }
            }
            Divider()
        }
        if rows.isEmpty, !panel.location.isArchive {
            Button("Новая папка…") { model.activate(panel); model.newFolder() }
            Button("Новый файл…") { model.activate(panel); model.newFile() }
            Button("Обновить") { model.refresh(panel) }
            Divider()
        }
        ForEach(BrowserAction.allCases.filter { model.supported($0, panel: panel, selection: rows) }) { action in
            Button(action.label) { model.perform(action, in: panel, selection: rows) }
        }
        let tools = FileTool.allCases.filter { model.supportsTool($0, rows: rows) }
        if !tools.isEmpty {
            Menu("Инструменты файла") {
                ForEach(tools) { tool in Button(tool.rawValue) { model.useTool(tool, rows: rows) } }
            }
        }
    }

    /// Отображает пояснение для пустой папки или пустого результата фильтра.
    private func empty(filtering: Bool) -> some View {
        VStack(spacing: 10) {
            Image(systemName: filtering ? "magnifyingglass" : (panel.location.isArchive ? "archivebox" : "folder"))
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(Palette.accent)
                .frame(width: 51, height: 51)
                .background(Palette.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
            Text(filtering ? "Совпадений нет" : (panel.location.isArchive ? "Архив пуст" : "В папке пока пусто"))
                .font(.system(size: 15, weight: .semibold))
            if !filtering, !panel.location.isArchive {
                Button("Открыть архив…", action: model.chooseArchive)
                    .buttonStyle(.link)
                    .font(.system(size: 12))
            }
        }
        .padding(.bottom, 3)
    }
}

private struct StatusBar: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var panel: BrowserPanel

    var body: some View {
        let rows = panel.visibleRows(showHidden: model.showHidden)
        let selected = panel.selected
        let executable = ArchiveEngine.executable(for: model.settings)
        HStack(spacing: 10) {
            if let activity = model.activity {
                ProgressView().controlSize(.small)
                Text(activity).foregroundStyle(Palette.text)
                if model.archiveOperation != nil {
                    Button("Ход операции", action: model.revealProgress).buttonStyle(.link)
                }
                Button("Отменить", action: model.cancel)
                    .buttonStyle(.link)
            } else if let notice = model.notice {
                Image(systemName: "info.circle.fill").foregroundStyle(Palette.accent)
                Text(notice).foregroundStyle(Palette.text).lineLimit(1)
            } else {
                Image(systemName: panel.location.isArchive ? "archivebox" : "folder")
                    .foregroundStyle(Palette.accent)
                Text(panel.location.isArchive ? "Содержимое архива" : "Локальные файлы")
            }
            Spacer()
            Text("Объекты: \(rows.count)")
            if !selected.isEmpty {
                Divider().frame(height: 12)
                Text("Выбрано: \(selected.count)")
                let sizes = selected.compactMap(\.size)
                if !sizes.isEmpty { Text(FileRow.formattedTotalSize(sizes)).monospacedDigit() }
            }
            Divider().frame(height: 12)
            Circle()
                .fill(executable == nil ? Palette.amber : Palette.accent)
                .frame(width: 5, height: 5)
                .accessibilityHidden(true)
            Text(executable == nil ? "7‑Zip не найден" : "Движок 7‑Zip")
                .help(executable?.path ?? "Укажите движок 7‑Zip в настройках")
        }
        .font(.system(size: 11))
        .foregroundStyle(Palette.secondary)
        .padding(.horizontal, 15)
        .frame(height: 33)
        .background(Palette.window)
    }
}
