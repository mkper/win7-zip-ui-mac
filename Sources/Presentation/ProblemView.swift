import Arc7zLocalization
import SwiftUI

struct ProblemView: View {
    let problem: BrowserProblem
    let dismiss: () -> Void
    @State private var expanded = false

    var body: some View {
        DialogFrame(title: L10n.text("dialog.couldNotCompleteTheOperation"), subtitle: problem.title,
                    icon: "exclamationmark.triangle", width: 500) {
            if let detail = problem.detail, !detail.isEmpty {
                DisclosureGroup(L10n.text("dialog.details"), isExpanded: $expanded) {
                    ScrollView {
                        Text(detail.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(height: 155)
                    .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 7))
                    .padding(.top, 6)
                }
            }
        } buttons: {
            Button(L10n.text("dialog.close"), action: dismiss).keyboardShortcut(.defaultAction)
        }
    }
}

#if DEBUG
#Preview {
    ProblemView(problem: .init(title: "Не удалось открыть архив", detail: "7-Zip · код 2")) {}
}
#endif
