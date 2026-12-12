import Foundation

struct ExtractRequest: Identifiable {
    let id = UUID()
    let archive: URL
    let selected: [FileRow]
    let initialDestination: URL
    let panel: BrowserPanel
    var remaining: [URL] = []
}
