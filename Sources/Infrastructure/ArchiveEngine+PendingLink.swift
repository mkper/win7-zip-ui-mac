import Foundation

extension ArchiveEngine {
    struct PendingLink {
        let staged: URL
        let relative: String
        let target: String
    }
}
