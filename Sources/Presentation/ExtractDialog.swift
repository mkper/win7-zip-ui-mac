import Arc7zDomain
import Arc7zLocalization
import SwiftUI

struct ExtractDialog: View {
    let model: BrowserModel
    let request: ExtractRequest
    @State private var destination: URL
    @State private var onlySelection: Bool
    @State private var policy: ConflictPolicy
    @State private var pathMode = ArchivePathMode.full
    @State private var eliminateRoot = false
    @State private var restoreLinks = false

    /// Устанавливает направление извлечения и правило конфликтов из запроса и настроек.
    init(model: BrowserModel, request: ExtractRequest) {
        self.model = model
        self.request = request
        _destination = State(initialValue: request.initialDestination)
        _onlySelection = State(initialValue: !request.selected.isEmpty)
        _policy = State(initialValue: model.settings.conflicts)
    }

    var body: some View {
        DialogFrame(title: L10n.text("dialog.extractFiles"),
                    subtitle: request.remaining.isEmpty ? request.archive.lastPathComponent : L10n.text("dialog.archives", request.remaining.count + 1),
                    icon: "arrow.down.to.line") {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    fieldLabel(L10n.text("dialog.extractTo"))
                    FolderField(title: L10n.text("dialog.extractionFolder"), model: model, folder: $destination)
                }
                GridRow {
                    fieldLabel(L10n.text("menu.files"))
                    Picker(L10n.text("menu.files"), selection: $onlySelection) {
                        Text(L10n.text("dialog.entireArchive")).tag(false)
                        if !request.selected.isEmpty { Text(L10n.text("dialog.selectedItemsOnly", request.selected.count)).tag(true) }
                    }
                    .labelsHidden()
                    .frame(width: 204, alignment: .leading)
                }
                GridRow {
                    fieldLabel(L10n.text("settings.whenNamesConflict"))
                    Picker(L10n.text("settings.whenNamesConflict"), selection: $policy) {
                        ForEach(ConflictPolicy.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 204, alignment: .leading)
                }
                GridRow {
                    fieldLabel(L10n.text("dialog.paths"))
                    Picker(L10n.text("dialog.paths"), selection: $pathMode) {
                        ForEach(ArchivePathMode.allCases) { Text($0.title).tag($0) }
                    }.labelsHidden()
                }
                if pathMode == .full {
                    GridRow {
                        Color.clear.frame(width: 1, height: 1)
                        Toggle(L10n.text("dialog.removeDuplicateRootFolder"), isOn: $eliminateRoot)
                    }
                    GridRow {
                        Color.clear.frame(width: 1, height: 1)
                        Toggle(L10n.text("dialog.restoreRelativeLinks"), isOn: $restoreLinks)
                    }
                }
            }
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: L10n.text("browser.extract")) {
                model.dismissDialog {
                    model.extract(request, destination: destination, onlySelection: onlySelection, policy: policy,
                                  pathMode: pathMode, eliminateRoot: eliminateRoot, restoreLinks: restoreLinks)
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    let model = PreviewFixtures.browser()
    let selection = FileRow.archive(PreviewFixtures.listing, prefix: "")
    ExtractDialog(model: model, request: .init(archive: PreviewFixtures.archive, selected: selection,
                                             initialDestination: PreviewFixtures.destination, panel: model.primary))
}
#endif
