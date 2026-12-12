import Arc7zDomain
import Arc7zLocalization
import SwiftUI

struct PasswordDialog: View {
    let model: BrowserModel
    let request: PasswordRequest
    @State private var password = ""
    @State private var shown = false
    @FocusState private var focused: Bool

    var body: some View {
        DialogFrame(title: request.retry ? L10n.text("dialog.checkPassword") : L10n.text("dialog.enterPassword"),
                    subtitle: request.archive.lastPathComponent, icon: "lock", width: 395) {
            VStack(alignment: .leading) {
                if shown { TextField(L10n.text("dialog.archivePassword"), text: $password).textFieldStyle(.roundedBorder).focused($focused) }
                else { SecureField(L10n.text("dialog.archivePassword"), text: $password).textFieldStyle(.roundedBorder).focused($focused) }
                Toggle(L10n.text("dialog.showPassword"), isOn: $shown)
            }
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: L10n.text("dialog.continue"), enabled: !password.isEmpty && ArchiveNaming.validatePassword(password)) {
                model.dismissDialog { request.submit(password) }
            }
        }
        .onAppear { focused = true }
    }
}

#if DEBUG
#Preview {
    PasswordDialog(model: PreviewFixtures.browser(), request: .init(archive: PreviewFixtures.archive, retry: false) { _ in })
}
#endif
