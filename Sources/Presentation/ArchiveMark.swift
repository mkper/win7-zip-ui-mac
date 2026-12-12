import SwiftUI

struct ArchiveMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9).fill(
                LinearGradient(colors: [Color(red: 0.12, green: 0.53, blue: 0.42), Palette.button],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            Image(systemName: "archivebox.fill")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white, .white.opacity(0.68))
        }
        .frame(width: 33, height: 33)
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview {
    ArchiveMark().padding()
}
#endif
