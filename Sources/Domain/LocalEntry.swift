import Foundation

/// Metadata required to display a local folder without accessing the file system from a view.
package struct LocalEntry: Sendable {
    package let url: URL
    package let name: String
    package let isDirectory: Bool
    package let isLink: Bool
    package let size: Int64?
    package let modified: String?

    package init(url: URL, name: String, isDirectory: Bool, isLink: Bool, size: Int64?, modified: String?) {
        self.url = url
        self.name = name
        self.isDirectory = isDirectory
        self.isLink = isLink
        self.size = size
        self.modified = modified
    }
}
