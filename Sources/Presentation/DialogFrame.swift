import SwiftUI

struct DialogFrame<Content: View, Buttons: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    var width: CGFloat = 490
    @ViewBuilder let content: () -> Content
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 13) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 43, height: 43)
                    .background(Palette.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 19, weight: .semibold))
                        .lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .foregroundStyle(Palette.secondary)
                            .lineLimit(3)
                            .truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(22)

            content()
                .padding(.horizontal, 22)
            HStack(spacing: 9) {
                Spacer()
                buttons()
            }
            .padding(20)
        }
        .frame(width: width)
        .background(Palette.window)
        .tint(Palette.accent)
    }
}

/// Оформляет подпись поля в диалоге.
func fieldLabel(_ name: String) -> some View {
    Text(name).foregroundStyle(Palette.secondary).gridColumnAlignment(.trailing)
}

#if DEBUG
#Preview {
    DialogFrame(title: "Сведения об архиве", subtitle: "Reports.7z", icon: "archivebox") {
        fieldLabel("Формат")
    } buttons: {
        MainButton(title: "Закрыть") {}
    }
}
#endif
