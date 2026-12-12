import Arc7zDomain
import Foundation

struct EditorRequest: Identifiable {
    let id = UUID()
    let name: String
    let file: URL
    let listing: ArchiveListing
    let prefix: String
    let password: String?
    let originalVersion: FileVersion
}
