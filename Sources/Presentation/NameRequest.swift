import Foundation

struct NameRequest: Identifiable {
    let id = UUID()
    let title: String
    let oldName: String
    var acceptsPattern = false
    let submit: (String) -> Void
}
