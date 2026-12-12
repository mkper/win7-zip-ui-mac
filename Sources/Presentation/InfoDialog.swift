import Arc7zLocalization
import SwiftUI

struct InfoDialog: View {
    let model: BrowserModel
    let request: InfoRequest

    var body: some View {
        DialogFrame(title: request.title, subtitle: request.subtitle, icon: request.icon) {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 11) {
                ForEach(request.fields.indices, id: \.self) { index in
                    let field = request.fields[index]
                    GridRow {
                        fieldLabel(field.0)
                        Text(field.1)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(13)
            .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 8))
        } buttons: {
            Button(L10n.text("dialog.close")) { model.dialog = nil }
                .keyboardShortcut(.defaultAction)
        }
    }
}

#if DEBUG
#Preview {
    InfoDialog(model: PreviewFixtures.browser(), request: .init(
        title: "Reports.7z", subtitle: "Сведения об архиве", icon: "archivebox",
        fields: [("Формат", "7z"), ("Размер архива", "1 MB"), ("Метод", "LZMA2")]
    ))
}
#endif
