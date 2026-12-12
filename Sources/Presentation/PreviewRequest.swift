import Arc7zDomain
import Foundation

struct PreviewRequest: Identifiable {
    enum Content {
        case local(URL)
        case archive(ArchivePreview)
    }

    let id = UUID()
    let title: String
    let content: Content
}
