import AppKit
import Arc7zLocalization
import SwiftUI

struct ReportDialog: View {
    let model: BrowserModel
    let request: ReportRequest

    var body: some View {
        DialogFrame(title: request.title, subtitle: "", icon: "list.bullet.rectangle", width: 660) {
            ScrollView([.horizontal, .vertical]) {
                Text(request.text)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }.frame(height: 265)
        } buttons: {
            Button(L10n.text("dialog.copy")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(request.text, forType: .string)
            }
            MainButton(title: L10n.text("dialog.close")) { model.dialog = nil }
        }
    }
}

#if DEBUG
#Preview {
    ReportDialog(model: PreviewFixtures.browser(), request: .init(title: "Проверка целостности",
                                                                 text: "Reports.7z\nОшибок нет."))
}
#endif
