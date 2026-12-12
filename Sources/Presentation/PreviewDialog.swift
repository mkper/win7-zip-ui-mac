import Arc7zLocalization
import SwiftUI

struct PreviewDialog: View {
    let model: BrowserModel
    let request: PreviewRequest

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(request.title, systemImage: "doc")
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if case .local(let url) = request.content {
                    Button(L10n.text("browserView.openInApp")) { model.openInApplication(url) }
                } else {
                    Text(L10n.text("dialog.archivePreview"))
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.secondary)
                }
                Button(L10n.text("dialog.close")) { model.dialog = nil }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(13)
            Divider()
            switch request.content {
            case .local(let url):
                QuickLookView(url: url)
            case .archive(let preview):
                ArchivePreviewView(preview: preview, name: request.title)
            }
        }
        .frame(width: 680, height: 480)
        .background(Palette.window)
    }
}

#if DEBUG
#Preview {
    PreviewDialog(model: PreviewFixtures.browser(), request: .init(title: "Report.txt", content: .archive(PreviewFixtures.preview)))
}
#endif
