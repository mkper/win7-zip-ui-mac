package struct ArchiveEntry: Sendable {
    package let path: String
    package let rawPath: String
    package let isDirectory: Bool
    package let size: Int64?
    package let packedSize: Int64?
    package let modified: String?
    package let attributes: String?
    package let crc: String?
    package let method: String?
    package let encrypted: Bool
    package let isLink: Bool
    package var comment: String?

    /// Создаёт запись из метаданных архивного адаптера.
    package init(path: String, rawPath: String, isDirectory: Bool, size: Int64?, packedSize: Int64?,
                 modified: String?, attributes: String?, crc: String?, method: String?, encrypted: Bool,
                 isLink: Bool, comment: String? = nil) {
        self.path = path
        self.rawPath = rawPath
        self.isDirectory = isDirectory
        self.size = size
        self.packedSize = packedSize
        self.modified = modified
        self.attributes = attributes
        self.crc = crc
        self.method = method
        self.encrypted = encrypted
        self.isLink = isLink
        self.comment = comment
    }
}
