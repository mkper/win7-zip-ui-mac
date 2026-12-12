import Arc7zDomain
import Arc7zLocalization
import SwiftUI

struct TransferDialog: View {
    let model: BrowserModel
    let request: TransferRequest
    @State private var destination: URL
    @State private var policy = ConflictPolicy.ask

    /// Заполняет диалог копирования или перемещения исходным каталогом назначения.
    init(model: BrowserModel, request: TransferRequest) {
        self.model = model
        self.request = request
        _destination = State(initialValue: request.initialDestination)
    }

    var body: some View {
        let title = request.move ? L10n.text("dialog.moveItems") : L10n.text("dialog.copyItems")
        DialogFrame(title: title,
                    subtitle: request.items.count == 1 ? request.items[0].name : L10n.text("browser.selectedItems", request.items.count),
                    icon: request.move ? "arrow.right" : "document.on.document") {
            VStack(alignment: .leading, spacing: 10) {
                FolderField(title: L10n.text("dialog.destinationFolder"), model: model, folder: $destination)
                Picker(L10n.text("settings.whenNamesConflict"), selection: $policy) {
                    ForEach(ConflictPolicy.allCases) { Text($0.title).tag($0) }
                }
            }
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: request.move ? L10n.text("browser.move") : L10n.text("browser.copy")) {
                model.dismissDialog { model.transfer(request, to: destination, policy: policy) }
            }
        }
    }
}

#if DEBUG
#Preview {
    let model = PreviewFixtures.browser()
    TransferDialog(model: model, request: .init(items: FileRow.local(PreviewFixtures.localEntries),
                                              initialDestination: PreviewFixtures.destination, move: false,
                                              panel: model.primary))
}
#endif
