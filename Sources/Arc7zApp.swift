import AppKit
import SwiftUI

@main
struct Arc7zApp: App {
    @StateObject private var model = BrowserModel()
    @NSApplicationDelegateAdaptor(FinderServices.self) private var services

    var body: some Scene {
        Window("Архиватор 7z", id: "browser") {
            BrowserView(model: model)
                .onAppear { services.attach(model) }
        }
        .defaultSize(width: 1090, height: 660)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands { BrowserCommands(model: model) }

        Settings {
            ArchiveSettingsView(model: model)
        }
    }
}

private struct BrowserCommands: Commands {
    @ObservedObject var model: BrowserModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Открыть архив…", action: model.chooseArchive)
                .keyboardShortcut("o")
                .disabled(model.busy)
            Button("Открыть папку…", action: model.chooseDirectory)
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(model.busy)
            Divider()
            Button("Новая папка…", action: model.newFolder)
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(model.active.location.isArchive || model.busy)
            Button("Новый файл…", action: model.newFile)
                .keyboardShortcut("n")
                .disabled(model.active.location.isArchive || model.busy)
        }
        CommandMenu("Архив") {
            item(.add).keyboardShortcut("a", modifiers: [.command, .shift])
            item(.extract).keyboardShortcut("e")
            item(.test).keyboardShortcut("t")
            Menu("Режим обновления") {
                ForEach(ArchiveUpdateMode.allCases) { mode in
                    Button(mode.rawValue) { model.chooseArchiveUpdate(mode) }
                }
            }
            .disabled(model.busy || model.active.listing == nil || !model.writable(model.active))
            Divider()
            Button("Просмотреть файл", action: model.previewSelection)
                .keyboardShortcut(KeyEquivalent("\u{f706}"), modifiers: [])
                .disabled(model.busy || model.active.selected.count != 1
                          || model.active.selected.first?.isDirectory != false)
            item(.info).keyboardShortcut("i")
            Button("Открыть выделенное как архив") {
                if let row = model.active.selected.first { model.openAsArchive(row, in: model.active) }
            }.disabled(model.busy || model.active.selected.count != 1 || model.active.selected.first?.isDirectory != false)
        }
        CommandMenu("Файлы") {
            item(.copy).keyboardShortcut(KeyEquivalent("\u{f708}"), modifiers: [])
            item(.move).keyboardShortcut(KeyEquivalent("\u{f709}"), modifiers: [])
            Button("Переименовать…") {
                if let row = model.active.selected.first {
                    model.rename(row, in: model.active)
                }
            }
            .keyboardShortcut(KeyEquivalent("\u{f705}"), modifiers: [])
            .disabled(model.active.selected.count != 1 || !model.writable(model.active) || model.busy)
            Button("Редактировать…") { model.editSelection() }
                .keyboardShortcut(KeyEquivalent("\u{f707}"), modifiers: [])
                .disabled(model.busy || model.active.selected.count != 1 || model.active.selected.first?.isDirectory != false
                          || !model.writable(model.active))
            item(.delete).keyboardShortcut(.delete, modifiers: [.command])
            Divider()
            Button("Выбрать все файлы", action: model.selectAll)
                .keyboardShortcut("a", modifiers: [.command, .option])
            Button("Снять выделение") { model.changeSelection() }
            Button("Инвертировать выделение") { model.changeSelection(invert: true) }
            Button("Выделить по типу") { model.changeSelection(byType: true) }
            Button("Снять выделение по типу") { model.changeSelection(byType: true, remove: true) }
            Button("Выделить по маске…") { model.selectByMask() }
            Button("Снять выделение по маске…") { model.selectByMask(remove: true) }
        }
        CommandGroup(after: .sidebar) {
            Picker("Вид списка", selection: Binding(get: { model.preferences.viewMode }, set: { mode in
                model.changePreferences { $0.viewMode = mode }
            })) {
                ForEach(BrowserViewMode.allCases) { Text($0.rawValue).tag($0) }
            }
            Toggle("Плоский вид", isOn: Binding(get: { model.active.flat }, set: { _ in model.toggleFlat() }))
                .disabled(model.busy)
            Toggle("Обновлять локальные папки", isOn: Binding(get: { model.preferences.autoRefresh }, set: { enabled in
                model.changePreferences { $0.autoRefresh = enabled }
            }))
            Menu("Панель инструментов") {
                Toggle("Показывать панель", isOn: Binding(get: { model.preferences.toolbar }, set: { enabled in
                    model.changePreferences { $0.toolbar = enabled }
                }))
                Toggle("Подписи кнопок", isOn: Binding(get: { model.preferences.toolbarLabels }, set: { enabled in
                    model.changePreferences { $0.toolbarLabels = enabled }
                }))
                Toggle("Крупные кнопки", isOn: Binding(get: { model.preferences.largeButtons }, set: { enabled in
                    model.changePreferences { $0.largeButtons = enabled }
                }))
            }
            Toggle("Две панели", isOn: Binding(get: { model.split }, set: { _ in model.toggleSplit() }))
                .keyboardShortcut(KeyEquivalent("\u{f70c}"), modifiers: [])
            Toggle("Боковая панель", isOn: $model.sidebarVisible)
                .keyboardShortcut("s", modifiers: [.command, .option])
            Toggle("Показывать скрытые файлы",
                   isOn: Binding(get: { model.showHidden }, set: { _ in model.toggleHidden() }))
                .keyboardShortcut(".", modifiers: [.command, .shift])
            Divider()
            Button("Обновить") { model.refresh(model.active) }
                .keyboardShortcut("r")
                .disabled(model.busy)
            Button("Изменить путь") { model.pathFocus += 1 }
                .keyboardShortcut("l")
                .disabled(model.busy)
            Button("Фильтр по имени") { model.searchFocus += 1 }
                .keyboardShortcut("f")
        }
        CommandMenu("Переход") {
            Button("Назад") { model.goBack(model.active) }
                .keyboardShortcut(.leftArrow, modifiers: [.command])
                .disabled(model.busy)
            Button("Вперёд") { model.goForward(model.active) }
                .keyboardShortcut(.rightArrow, modifiers: [.command])
                .disabled(model.busy)
            Button("Уровень выше") { model.goUp(model.active) }
                .keyboardShortcut(.upArrow, modifiers: [.command])
                .disabled(model.busy)
            Button(model.preferences.favorites.contains(model.active.location.url.path)
                   ? "Убрать папку из избранного" : "Добавить папку в избранное", action: model.toggleFavorite)
                .disabled(model.busy || model.active.location.isArchive)
            Menu("История папок") {
                ForEach(model.preferences.folderHistory, id: \.self) { path in
                    Button(path) { model.openFolder(path) }
                }
            }.disabled(model.busy || model.preferences.folderHistory.isEmpty)
        }
        CommandMenu("Инструменты") {
            ForEach(FileTool.allCases) { tool in
                Button(tool.rawValue) { model.useTool(tool) }
                    .disabled(!model.supportsTool(tool, rows: model.active.selected))
            }
            Divider()
            Button("Тест производительности…", action: model.benchmark).disabled(model.busy)
            Button("Очистить старые временные файлы", action: model.clearTemporaryFiles).disabled(model.busy)
        }
    }

    /// Создаёт пункт меню с названием и доступностью команды для активной панели.
    private func item(_ action: BrowserAction) -> some View {
        Button(action.label) { model.perform(action) }
            .disabled(!model.supported(action, panel: model.active))
    }
}
