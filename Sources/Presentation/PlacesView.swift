import Arc7zLocalization
import Foundation
import SwiftUI

struct PlacesView: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var panel: BrowserPanel

    private var places: [Place] {
        let home = model.home
        return [
            Place(title: L10n.text("browserView.homeFolder"), icon: "house", url: home),
            Place(title: L10n.text("browserView.desktop"), icon: "desktopcomputer", url: home.appendingPathComponent("Desktop")),
            Place(title: L10n.text("browserView.documents"), icon: "doc.text", url: home.appendingPathComponent("Documents")),
            Place(title: L10n.text("browserView.downloads"), icon: "arrow.down.circle", url: home.appendingPathComponent("Downloads")),
            Place(title: L10n.text("browserView.disk"), icon: "internaldrive", url: URL(fileURLWithPath: "/"))
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle(L10n.text("browserView.places"))
                    ForEach(places) { place in
                        entry(place.title, icon: place.icon, selected: panel.location == .folder(place.url)) {
                            model.navigate(.folder(place.url), in: panel)
                        }
                    }
                    entry(L10n.text("browserView.otherFolder"), icon: "ellipsis", selected: false, action: model.chooseDirectory)

                    if !model.preferences.favorites.isEmpty {
                        sectionTitle(L10n.text("browserView.favorites")).padding(.top, 12)
                        ForEach(model.preferences.favorites, id: \.self) { path in
                            let url = URL(fileURLWithPath: path)
                            entry(url.lastPathComponent.isEmpty ? path : url.lastPathComponent, icon: "star",
                                  selected: panel.location == .folder(url)) { model.openFolder(path) }
                                .help(path)
                                .contextMenu {
                                    Button(L10n.text("browserView.removeFromFavorites")) {
                                        model.changePreferences { $0.favorites.removeAll { $0 == path } }
                                    }
                                }
                        }
                    }
                    if !model.recent.isEmpty {
                        Rectangle().fill(Palette.divider).frame(height: 1)
                            .padding(.vertical, 11).padding(.horizontal, 5)
                        sectionTitle(L10n.text("browserView.recentArchives"))
                        ForEach(model.recent, id: \.path) { url in
                            entry(url.lastPathComponent, icon: "archivebox",
                                  selected: panel.location.isArchive && panel.location.url == url) {
                                model.openArchive(url)
                            }
                            .help(url.path)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 16)
            }
            Spacer(minLength: 0)
        }
        .background(Palette.sidebar)
    }

    /// Формирует заголовок группы элементов боковой панели.
    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.9)
            .foregroundStyle(Palette.secondary)
            .padding(.horizontal, 9)
            .padding(.bottom, 5)
            .accessibilityAddTraits(.isHeader)
    }

    /// Показывает кнопку места или закладки и отображает текущее выделение.
    private func entry(_ caption: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(selected ? Palette.accent : Palette.secondary)
                    .frame(width: 19)
                Text(caption)
                    .font(.system(size: 12, weight: selected ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
        }
        .buttonStyle(ActionButtonStyle(active: selected))
        .disabled(model.busy)
    }
}

#if DEBUG
#Preview {
    let model = PreviewFixtures.browser()
    PlacesView(model: model, panel: model.primary)
        .frame(width: 190, height: 420)
}
#endif
