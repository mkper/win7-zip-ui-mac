import Arc7zDomain
import Arc7zLocalization
import AppKit
import SwiftUI

package struct BrowserView: View {
    @ObservedObject var model: BrowserModel

    package init(model: BrowserModel) { self.model = model }

    package var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.preferences.toolbar {
                ActionStrip(model: model, panel: model.active)
                Divider()
            }
            HStack(spacing: 0) {
                if model.sidebarVisible {
                    PlacesView(model: model, panel: model.active)
                        .frame(width: 190)
                    Divider()
                }
                if model.split {
                    HSplitView {
                        BrowserPane(model: model, panel: model.primary, compact: true)
                            .frame(minWidth: 270)
                        BrowserPane(model: model, panel: model.secondary, compact: true)
                            .frame(minWidth: 270)
                    }
                } else {
                    BrowserPane(model: model, panel: model.primary, compact: false)
                }
            }
            Divider()
            StatusBar(model: model, panel: model.active)
        }
        .background(Palette.window)
        .tint(Palette.accent)
        .frame(minWidth: 790, minHeight: 470)
        .sheet(item: $model.dialog, onDismiss: model.dialogDidDismiss) { dialog in
            DialogView(model: model, dialog: dialog)
        }
        .sheet(item: $model.problem) { problem in
            ProblemView(problem: problem) { model.problem = nil }
        }
        .task {
            model.start()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { break }
                model.refreshIfEnabled()
            }
        }
        .onOpenURL { model.openArchive($0) }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ArchiveMark()
            Text(L10n.text("app.name"))
                .font(.system(size: 18, weight: .semibold))
                .tracking(-0.42)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: model.chooseArchive) {
                Label(L10n.text("browser.openArchive"), systemImage: "folder")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .frame(height: 31)
            }
            .buttonStyle(ActionButtonStyle())
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.divider).allowsHitTesting(false))
            .help(L10n.text("browserView.openArchiveO"))
            .disabled(model.busy)
            Divider().frame(height: 19).padding(.horizontal, 3)
            Button { model.toggleSplit() } label: {
                Image(systemName: "rectangle.split.2x1")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 32, height: 31)
            }
            .buttonStyle(ActionButtonStyle(active: model.split))
            .help(L10n.text("browserView.twoPanelsF9"))
            .accessibilityLabel(L10n.text("menu.twoPanels"))
            Button { model.sidebarVisible.toggle() } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 32, height: 31)
            }
            .buttonStyle(ActionButtonStyle(active: model.sidebarVisible))
            .help(L10n.text("menu.sidebar"))
            .accessibilityLabel(L10n.text("menu.sidebar"))
            SettingsLink {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 32, height: 31)
            }
            .buttonStyle(ActionButtonStyle())
            .help(L10n.text("browserView.zipSettings"))
            .accessibilityLabel(L10n.text("browserView.zipSettingsTitle"))
        }
        .padding(.leading, 82)
        .padding(.trailing, 17)
        .frame(height: 57)
    }
}

#if DEBUG
#Preview {
    BrowserView(model: PreviewFixtures.browser())
        .frame(width: 1050, height: 620)
}
#endif
