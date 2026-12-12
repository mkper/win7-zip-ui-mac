import Arc7zLocalization
import Foundation
import SwiftUI

struct FolderField: View {
    let title: String
    let model: BrowserModel
    @Binding var folder: URL

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "folder").foregroundStyle(Palette.accent)
            Text(folder.path)
                .truncationMode(.middle)
                .lineLimit(1)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(folder.path)
            Button(L10n.text("settings.choose")) {
                model.chooseFolder(title: title, initial: folder) { folder = $0 }
            }
        }
    }
}

#if DEBUG
#Preview {
    FolderField(title: "Папка назначения", model: PreviewFixtures.browser(),
                folder: .constant(PreviewFixtures.destination))
        .padding()
        .frame(width: 490)
}
#endif
