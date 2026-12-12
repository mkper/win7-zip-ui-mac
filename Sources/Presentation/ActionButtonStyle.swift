import SwiftUI

struct ActionButtonStyle: ButtonStyle {
    var prominent = false
    var active = false

    /// Создаёт кнопку с учётом оформления, состояния нажатия и доступности.
    func makeBody(configuration: Configuration) -> some View {
        ActionButtonLabel(label: configuration.label, pressed: configuration.isPressed,
                          prominent: prominent, active: active)
    }
}

#if DEBUG
#Preview {
    HStack {
        Button { } label: { Label("Добавить", systemImage: "plus").padding(8) }
            .buttonStyle(ActionButtonStyle(prominent: true))
        Button { } label: { Label("Сведения", systemImage: "info.circle").padding(8) }
            .buttonStyle(ActionButtonStyle(active: true))
    }
    .padding()
}
#endif
