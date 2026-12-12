import Arc7zLocalization
import SwiftUI

struct EditorDialog: View {
    let model: BrowserModel
    let request: EditorRequest

    var body: some View {
        DialogFrame(title: L10n.text("dialog.editFileFromArchive"), subtitle: request.name, icon: "pencil") {
            Text(L10n.text("dialog.saveYourChangesInTheEditorThenWriteThe"))
                .foregroundStyle(Palette.secondary)
        } buttons: {
            Button(L10n.text("dialog.openEditor")) { model.launchEditor(request.file) }
            CancelButton { model.dialog = nil }
            MainButton(title: L10n.text("dialog.saveToArchive")) { model.dismissDialog { model.commitEditor(request) } }
        }
    }
}

#if DEBUG
#Preview {
    EditorDialog(model: PreviewFixtures.browser(), request: .init(name: "Report.txt",
                                                                 file: PreviewFixtures.file,
                                                                 listing: PreviewFixtures.listing,
                                                                 prefix: "", password: nil,
                                                                 originalVersion: PreviewFixtures.version))
}
#endif
