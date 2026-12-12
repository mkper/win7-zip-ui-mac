import Arc7zDomain
import Arc7zLocalization
import SwiftUI

package struct BrowserCommands: Commands {
    @ObservedObject var model: BrowserModel

    package init(model: BrowserModel) { self.model = model }

    package var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(L10n.text("menu.openArchive"), action: model.chooseArchive)
                .keyboardShortcut("o")
                .disabled(model.busy)
            Button(L10n.text("menu.openFolder"), action: model.chooseDirectory)
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(model.busy)
            Divider()
            Button(L10n.text("menu.newFolder"), action: model.newFolder)
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(model.active.location.isArchive || model.busy)
            Button(L10n.text("menu.newFile"), action: model.newFile)
                .keyboardShortcut("n")
                .disabled(model.active.location.isArchive || model.busy)
        }
        CommandMenu(L10n.text("menu.archive")) {
            item(.add).keyboardShortcut("a", modifiers: [.command, .shift])
            item(.extract).keyboardShortcut("e")
            item(.test).keyboardShortcut("t")
            Menu(L10n.text("menu.updateMode")) {
                ForEach(ArchiveUpdateMode.allCases) { mode in
                    Button(mode.title) { model.chooseArchiveUpdate(mode) }
                }
            }
            .disabled(model.busy || model.active.listing == nil || !model.writable(model.active))
            Divider()
            Button(L10n.text("menu.previewFile"), action: model.previewSelection)
                .keyboardShortcut(KeyEquivalent("\u{f706}"), modifiers: [])
                .disabled(model.busy || model.active.selected.count != 1
                          || model.active.selected.first?.isDirectory != false)
            item(.info).keyboardShortcut("i")
            Button(L10n.text("menu.openSelectionAsArchive")) {
                if let row = model.active.selected.first { model.openAsArchive(row, in: model.active) }
            }.disabled(model.busy || model.active.selected.count != 1 || model.active.selected.first?.isDirectory != false)
        }
        CommandMenu(L10n.text("menu.files")) {
            item(.copy).keyboardShortcut(KeyEquivalent("\u{f708}"), modifiers: [])
            item(.move).keyboardShortcut(KeyEquivalent("\u{f709}"), modifiers: [])
            Button(L10n.text("menu.rename")) {
                if let row = model.active.selected.first {
                    model.rename(row, in: model.active)
                }
            }
            .keyboardShortcut(KeyEquivalent("\u{f705}"), modifiers: [])
            .disabled(model.active.selected.count != 1 || !model.writable(model.active) || model.busy)
            Button(L10n.text("menu.edit")) { model.editSelection() }
                .keyboardShortcut(KeyEquivalent("\u{f707}"), modifiers: [])
                .disabled(model.busy || model.active.selected.count != 1 || model.active.selected.first?.isDirectory != false
                          || !model.writable(model.active))
            item(.delete).keyboardShortcut(.delete, modifiers: [.command])
            Divider()
            Button(L10n.text("menu.selectAllFiles"), action: model.selectAll)
                .keyboardShortcut("a", modifiers: [.command, .option])
            Button(L10n.text("menu.deselectAll")) { model.changeSelection() }
            Button(L10n.text("menu.invertSelection")) { model.changeSelection(invert: true) }
            Button(L10n.text("menu.selectByType")) { model.changeSelection(byType: true) }
            Button(L10n.text("menu.deselectByType")) { model.changeSelection(byType: true, remove: true) }
            Button(L10n.text("menu.selectByPattern")) { model.selectByMask() }
            Button(L10n.text("menu.deselectByPattern")) { model.selectByMask(remove: true) }
        }
        CommandGroup(after: .sidebar) {
            Picker(L10n.text("menu.listView"), selection: Binding(get: { model.preferences.viewMode }, set: { mode in
                model.changePreferences { $0.viewMode = mode }
            })) {
                ForEach(BrowserViewMode.allCases) { Text($0.title).tag($0) }
            }
            Toggle(L10n.text("menu.flatView"), isOn: Binding(get: { model.active.flat }, set: { _ in model.toggleFlat() }))
                .disabled(model.busy)
            Toggle(L10n.text("menu.refreshLocalFoldersAutomatically"), isOn: Binding(get: { model.preferences.autoRefresh }, set: { enabled in
                model.changePreferences { $0.autoRefresh = enabled }
            }))
            Menu(L10n.text("menu.toolbar")) {
                Toggle(L10n.text("menu.showToolbar"), isOn: Binding(get: { model.preferences.toolbar }, set: { enabled in
                    model.changePreferences { $0.toolbar = enabled }
                }))
                Toggle(L10n.text("menu.buttonLabels"), isOn: Binding(get: { model.preferences.toolbarLabels }, set: { enabled in
                    model.changePreferences { $0.toolbarLabels = enabled }
                }))
                Toggle(L10n.text("menu.largeButtons"), isOn: Binding(get: { model.preferences.largeButtons }, set: { enabled in
                    model.changePreferences { $0.largeButtons = enabled }
                }))
            }
            Toggle(L10n.text("menu.twoPanels"), isOn: Binding(get: { model.split }, set: { _ in model.toggleSplit() }))
                .keyboardShortcut(KeyEquivalent("\u{f70c}"), modifiers: [])
            Toggle(L10n.text("menu.sidebar"), isOn: $model.sidebarVisible)
                .keyboardShortcut("s", modifiers: [.command, .option])
            Toggle(L10n.text("menu.showHiddenFiles"),
                   isOn: Binding(get: { model.showHidden }, set: { _ in model.toggleHidden() }))
                .keyboardShortcut(".", modifiers: [.command, .shift])
            Divider()
            Button(L10n.text("menu.refresh")) { model.refresh(model.active) }
                .keyboardShortcut("r")
                .disabled(model.busy)
            Button(L10n.text("menu.editPath")) { model.pathFocus += 1 }
                .keyboardShortcut("l")
                .disabled(model.busy)
            Button(L10n.text("menu.filterByName")) { model.searchFocus += 1 }
                .keyboardShortcut("f")
        }
        CommandMenu(L10n.text("menu.go")) {
            Button(L10n.text("menu.back")) { model.goBack(model.active) }
                .keyboardShortcut(.leftArrow, modifiers: [.command])
                .disabled(model.busy)
            Button(L10n.text("menu.forward")) { model.goForward(model.active) }
                .keyboardShortcut(.rightArrow, modifiers: [.command])
                .disabled(model.busy)
            Button(L10n.text("menu.upOneLevel")) { model.goUp(model.active) }
                .keyboardShortcut(.upArrow, modifiers: [.command])
                .disabled(model.busy)
            Button(model.preferences.favorites.contains(model.active.location.url.path)
                   ? L10n.text("menu.removeFolderFromFavorites") : L10n.text("menu.addFolderToFavorites"), action: model.toggleFavorite)
                .disabled(model.busy || model.active.location.isArchive)
            Menu(L10n.text("menu.folderHistory")) {
                ForEach(model.preferences.folderHistory, id: \.self) { path in
                    Button(path) { model.openFolder(path) }
                }
            }.disabled(model.busy || model.preferences.folderHistory.isEmpty)
        }
        CommandMenu(L10n.text("menu.tools")) {
            ForEach(FileTool.allCases) { tool in
                Button(tool.title) { model.useTool(tool) }
                    .disabled(!model.supportsTool(tool, rows: model.active.selected))
            }
            Divider()
            Button(L10n.text("menu.benchmark"), action: model.benchmark).disabled(model.busy)
            Button(L10n.text("menu.cleanUpOldTemporaryFiles"), action: model.clearTemporaryFiles).disabled(model.busy)
            Divider()
            Button(L10n.text("modules.install"), action: model.installModule).disabled(model.busy)
            if !model.modules.isEmpty {
                Menu(L10n.text("modules.remove")) {
                    ForEach(model.modules) { module in
                        Button(module.title) { model.removeModule(module.id) }
                    }
                }.disabled(model.busy)
                ForEach(model.modules) { module in
                    Menu(module.title) {
                        ForEach(module.commands) { command in
                            Button(command.title) { model.runModule(module, command: command) }
                        }
                    }.disabled(model.busy)
                }
            }
        }
    }

    /// Создаёт пункт меню с названием и доступностью команды для активной панели.
    private func item(_ action: BrowserAction) -> some View {
        Button(action.label) { model.perform(action) }
            .disabled(!model.supported(action, panel: model.active))
    }
}
