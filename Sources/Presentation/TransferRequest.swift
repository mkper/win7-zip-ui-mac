import Foundation

struct TransferRequest: Identifiable {
    let id = UUID()
    let items: [FileRow]
    let initialDestination: URL
    let move: Bool
    let panel: BrowserPanel
}
