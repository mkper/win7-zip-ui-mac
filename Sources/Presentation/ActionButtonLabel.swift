import SwiftUI

struct ActionButtonLabel<Label: View>: View {
    let label: Label
    let pressed: Bool
    let prominent: Bool
    let active: Bool
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false

    private var fill: Color {
        if prominent {
            return Palette.button.opacity(enabled ? (pressed ? 0.76 : (hover ? 0.88 : 1)) : 0.42)
        }
        if active { return Palette.accent.opacity(pressed ? 0.17 : 0.10) }
        return .primary.opacity(enabled ? (pressed ? 0.10 : (hover ? 0.055 : 0)) : 0)
    }

    var body: some View {
        label
            .foregroundStyle(prominent ? .white : (active ? Palette.accent : (enabled ? .primary : .secondary)))
            .opacity(enabled || prominent ? 1 : 0.44)
            .background(fill, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(RoundedRectangle(cornerRadius: 7))
            .onHover { hover = $0 }
    }
}

#if DEBUG
#Preview {
    ActionButtonLabel(label: Label("Сведения", systemImage: "info.circle").padding(8),
                      pressed: false, prominent: true, active: false)
        .padding()
}
#endif
