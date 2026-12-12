import Arc7zLocalization
import SwiftUI

struct CancelButton: View {
    let cancel: () -> Void

    var body: some View {
        Button(L10n.text("dialog.cancel"), role: .cancel, action: cancel)
            .keyboardShortcut(.cancelAction)
    }
}

#if DEBUG
#Preview {
    CancelButton {}.padding()
}
#endif
