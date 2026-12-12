import Arc7zLocalization
import SwiftUI

struct ActionStrip: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var panel: BrowserPanel

    var body: some View {
        HStack(spacing: 7) {
            ForEach(BrowserAction.allCases) { action in
                if action == .copy || action == .info {
                    Divider().frame(height: 20).padding(.horizontal, 2)
                }
                Button { model.perform(action) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: action.icon)
                            .font(.system(size: model.preferences.largeButtons ? 19 : 14, weight: .medium))
                            .foregroundStyle(action == .add ? .white : Palette.accent)
                        if model.preferences.toolbarLabels {
                            Text(action.label)
                                .font(.system(size: 12, weight: action == .add ? .semibold : .medium))
                        }
                    }
                    .padding(.horizontal, action == .add ? 13 : 8)
                    .frame(height: model.preferences.largeButtons ? 42 : 34)
                    .fixedSize()
                }
                .buttonStyle(ActionButtonStyle(prominent: action == .add))
                .help(L10n.text("common.titleWithDetail", action.label, action.shortcut))
                .accessibilityLabel(action.label)
                .disabled(!model.supported(action, panel: panel))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 17)
        .frame(height: model.preferences.largeButtons ? 59 : 53)
        .background(Palette.canvas.opacity(0.63))
    }
}

#if DEBUG
#Preview {
    let model = PreviewFixtures.browser()
    ActionStrip(model: model, panel: model.primary)
        .frame(width: 850)
}
#endif
