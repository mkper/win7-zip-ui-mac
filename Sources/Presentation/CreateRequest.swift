import Foundation

struct CreateRequest: Identifiable {
    let id = UUID()
    let source: URL
    let names: [String]
    let initialName: String
    let initialDestination: URL
    let panel: BrowserPanel
}
