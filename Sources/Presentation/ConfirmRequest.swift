import Arc7zLocalization
import Foundation

struct ConfirmRequest: Identifiable {
    let id = UUID()
    let detail: String
    var title = L10n.text("browser.deleteSelectedItems")
    var button = L10n.text("browser.delete")
    let submit: () -> Void
}
