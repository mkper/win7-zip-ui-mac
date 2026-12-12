import Arc7zLocalization
import SwiftUI

struct NameDialog: View {
    let model: BrowserModel
    let request: NameRequest
    @State private var name: String
    @FocusState private var focused: Bool

    /// Заполняет поле имени или маски данными запроса.
    init(model: BrowserModel, request: NameRequest) {
        self.model = model
        self.request = request
        _name = State(initialValue: request.oldName)
    }

    var body: some View {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        DialogFrame(title: request.title, subtitle: "", icon: "pencil", width: 390) {
            TextField(request.acceptsPattern ? L10n.text("dialog.forExampleTxt") : L10n.text("browserView.name"), text: $name)
                .textFieldStyle(.roundedBorder).focused($focused)
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: request.acceptsPattern ? L10n.text("dialog.apply") : L10n.text("settings.save"),
                       enabled: cleaned != request.oldName && (request.acceptsPattern ? !cleaned.isEmpty : validName(cleaned))) {
                model.dismissDialog { request.submit(cleaned) }
            }
        }
        .onAppear { focused = true }
    }
}

#if DEBUG
#Preview {
    NameDialog(model: PreviewFixtures.browser(), request: .init(title: "Переименовать", oldName: "Report.txt") { _ in })
}
#endif
