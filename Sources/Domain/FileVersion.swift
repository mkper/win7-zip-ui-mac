import Foundation

/// Identity and modification data used to detect changes while a file is open in the editor.
package struct FileVersion: Equatable, Sendable {
    package let modified: Date?
    package let size: UInt64?
    package let inode: UInt64?
    package let volume: UInt64?

    package init(modified: Date?, size: UInt64?, inode: UInt64?, volume: UInt64?) {
        self.modified = modified
        self.size = size
        self.inode = inode
        self.volume = volume
    }
}
