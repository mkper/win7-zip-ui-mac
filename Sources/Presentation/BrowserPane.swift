import Arc7zDomain
import Arc7zLocalization
import AppKit
import SwiftUI

struct BrowserPane: View {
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

    private var crumbs: [Crumb] {
        let location = panel.location
        let url = location.url
        let parentLocation = model.parent(of: location.prefix.isEmpty ? location : .archive(url, ""))
        let parent = parentLocation?.url ?? url.deletingLastPathComponent()
        let home = model.home
        let title = url == home ? L10n.text("browserView.homeFolder") : (url.path == "/" ? L10n.text("browserView.disk") : url.lastPathComponent)
        var result: [Crumb] = []
        if let parentLocation, !compact {
            let parentTitle = parent == home ? L10n.text("browserView.homeFolder") : (parent.path == "/" ? L10n.text("browserView.disk") : parent.lastPathComponent)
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
            navButton("chevron.left", L10n.text("menu.back"), enabled: !panel.back.isEmpty) { model.goBack(panel) }
            if !compact {
                navButton("chevron.right", L10n.text("menu.forward"), enabled: !panel.forward.isEmpty) { model.goForward(panel) }
            }
            navButton("arrow.up", L10n.text("menu.upOneLevel"), enabled: model.parent(of: panel.location) != nil) { model.goUp(panel) }
            if !compact {
                navButton("arrow.clockwise", L10n.text("menu.refresh"), enabled: true) { model.refresh(panel) }
            }
            locationBar.padding(.leading, 3)
            if compact {
                navButton("magnifyingglass", L10n.text("menu.filterByName"), enabled: true) {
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
                TextField(L10n.text("browserView.pathToAFolderOrArchive"), text: $pathText)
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
                .help(L10n.text("browserView.editPathL"))
                .accessibilityLabel(L10n.text("menu.editPath"))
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
            TextField(L10n.text("menu.filterByName"), text: $panel.search)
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
                .accessibilityLabel(L10n.text("browserView.clearFilter"))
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
        let home = model.home
        let title = location.prefix.split(separator: "/").last.map(String.init)
            ?? (url == home ? L10n.text("browserView.homeFolder") : (url.path == "/" ? L10n.text("browserView.disk") : url.lastPathComponent))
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
                        .help(L10n.text("browserView.archiveIsEncrypted"))
                        .accessibilityLabel(L10n.text("browserView.archiveIsEncrypted"))
                }
                Text(listing.type == "7z" ? "7z" : listing.type.uppercased())
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Palette.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 4))
                    .help(L10n.text("browserView.archiveFormat"))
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
            TableColumn(L10n.text("browserView.name"), value: \.name) { row in
                nameCell(row)
            }
            .width(min: compact ? 110 : 150, ideal: compact ? 190 : 300)
            if model.preferences.viewMode == .details {
                TableColumn(L10n.text("browser.size"), value: \.sizeOrder) { row in
                    numeric(row.sizeLabel)
                }
                .width(min: 72, ideal: 92, max: 160)
            }
            if model.preferences.viewMode == .details && panel.location.isArchive && !compact {
                TableColumn(L10n.text("browser.packedSize"), value: \.packedOrder) { row in
                    numeric(row.packedLabel)
                }
                .width(min: 110, ideal: 117, max: 170)
            }
            if model.preferences.viewMode == .details {
                TableColumn(L10n.text("browser.dateModified"), value: \.modifiedOrder) { row in
                    Text(row.modifiedLabel).monospacedDigit().lineLimit(1)
                }
                .width(min: 101, ideal: compact ? 114 : 134, max: 190)
            }
            if model.preferences.viewMode == .details && !compact {
                TableColumn(L10n.text("browser.kind"), value: \.kind) { row in
                    Text(row.kind).lineLimit(1)
                }
                .width(min: 67, ideal: 91, max: 180)
            }
            if model.preferences.viewMode == .details && panel.location.isArchive && !compact {
                TableColumn(L10n.text("common.crc"), value: \.crcOrder) { row in
                    Text(row.crc.flatMap { $0.isEmpty ? nil : $0 } ?? L10n.text("common.unavailable"))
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
                    .accessibilityLabel(L10n.text("browserView.encrypted"))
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
            Button(L10n.text("browser.open")) { model.openRow(row, in: panel) }
            if !row.isDirectory {
                Button(L10n.text("browserView.openAsArchive")) { model.openAsArchive(row, in: panel) }
                Button(L10n.text("menu.previewFile")) { model.preview(row, in: panel) }
                if model.writable(panel) { Button(L10n.text("menu.edit")) { model.editSelection(in: panel, row: row) } }
            }
            if !row.isDirectory, let url = row.localURL {
                Button(L10n.text("browserView.openInApp")) { model.openInApplication(url) }
            }
            if let url = row.localURL {
                Button(L10n.text("browserView.showInFinder")) { model.revealInFinder(url) }
            }
            if model.writable(panel) {
                Button(L10n.text("menu.rename")) { model.rename(row, in: panel) }
            }
            Divider()
        }
        if rows.isEmpty, !panel.location.isArchive {
            Button(L10n.text("menu.newFolder")) { model.activate(panel); model.newFolder() }
            Button(L10n.text("menu.newFile")) { model.activate(panel); model.newFile() }
            Button(L10n.text("menu.refresh")) { model.refresh(panel) }
            Divider()
        }
        ForEach(BrowserAction.allCases.filter { model.supported($0, panel: panel, selection: rows) }) { action in
            Button(action.label) { model.perform(action, in: panel, selection: rows) }
        }
        let tools = FileTool.allCases.filter { model.supportsTool($0, rows: rows) }
        if !tools.isEmpty {
            Menu(L10n.text("browserView.fileTools")) {
                ForEach(tools) { tool in Button(tool.title) { model.useTool(tool, rows: rows) } }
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
            Text(filtering ? L10n.text("browserView.noMatches") : (panel.location.isArchive ? L10n.text("browserView.archiveIsEmpty") : L10n.text("browserView.folderIsEmpty")))
                .font(.system(size: 15, weight: .semibold))
            if !filtering, !panel.location.isArchive {
                Button(L10n.text("menu.openArchive"), action: model.chooseArchive)
                    .buttonStyle(.link)
                    .font(.system(size: 12))
            }
        }
        .padding(.bottom, 3)
    }
}

#if DEBUG
#Preview {
    let model = PreviewFixtures.browser()
    BrowserPane(model: model, panel: model.primary, compact: false)
        .frame(width: 740, height: 420)
}
#endif
