import SwiftUI

struct MainButton: View {
    let title: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(!enabled)
    }
}

#if DEBUG
#Preview {
    HStack {
        MainButton(title: "Создать архив") {}
        MainButton(title: "Извлечь", enabled: false) {}
    }
    .padding()
}
#endif
