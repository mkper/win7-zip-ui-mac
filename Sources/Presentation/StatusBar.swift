import Arc7zLocalization
import SwiftUI

struct StatusBar: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var panel: BrowserPanel

    var body: some View {
        let rows = panel.visibleRows(showHidden: model.showHidden)
        let selected = panel.selected
        let executable = model.executable(for: model.settings)
        HStack(spacing: 10) {
            if let activity = model.activity {
                ProgressView().controlSize(.small)
                Text(activity).foregroundStyle(Palette.text)
                if model.archiveOperation != nil {
                    Button(L10n.text("browserView.operationProgress"), action: model.revealProgress).buttonStyle(.link)
                }
                Button(L10n.text("browserView.cancel"), action: model.cancel)
                    .buttonStyle(.link)
            } else if let notice = model.notice {
                Image(systemName: "info.circle.fill").foregroundStyle(Palette.accent)
                Text(notice).foregroundStyle(Palette.text).lineLimit(1)
            } else {
                Image(systemName: panel.location.isArchive ? "archivebox" : "folder")
                    .foregroundStyle(Palette.accent)
                Text(panel.location.isArchive ? L10n.text("browserView.archiveContents") : L10n.text("browserView.localFiles"))
            }
            Spacer()
            Text(L10n.text("browserView.items", rows.count))
            if !selected.isEmpty {
                Divider().frame(height: 12)
                Text(L10n.text("browserView.selected", selected.count))
                let sizes = selected.compactMap(\.size)
                if !sizes.isEmpty { Text(FileRow.formattedTotalSize(sizes)).monospacedDigit() }
            }
            Divider().frame(height: 12)
            Circle()
                .fill(executable == nil ? Palette.amber : Palette.accent)
                .frame(width: 5, height: 5)
                .accessibilityHidden(true)
            Text(executable == nil ? L10n.text("browserView.zipNotFound") : L10n.text("settings.zipEngine"))
                .help(executable?.path ?? L10n.text("browserView.setTheZipExecutableInSettings"))
        }
        .font(.system(size: 11))
        .foregroundStyle(Palette.secondary)
        .padding(.horizontal, 15)
        .frame(height: 33)
        .background(Palette.window)
    }
}

#if DEBUG
#Preview {
    let model = PreviewFixtures.browser(selectArchive: true)
    StatusBar(model: model, panel: model.primary)
        .frame(width: 850)
}
#endif
