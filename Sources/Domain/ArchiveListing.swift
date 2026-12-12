import Foundation

package struct ArchiveListing: Sendable {
    package let archive: URL
    package let properties: [String: String]
    package let entries: [ArchiveEntry]
    package let headersEncrypted: Bool

    package var type: String { properties["Type"] ?? archive.pathExtension }
    package var canModify: Bool {
        ["7z", "zip", "tar", "wim"].contains(type.lowercased())
            && (properties["Volumes"].flatMap(Int.init) ?? 1) <= 1 && properties["Offset"] == nil
            && (properties["Images"].flatMap(Int.init) ?? 1) <= 1
            && !ArchiveNaming.isVolume(archive)
    }
    package var encrypted: Bool { headersEncrypted || entries.contains(where: \.encrypted) }

    /// Объединяет метаданные архива, записи и признак шифрования заголовков.
    package init(archive: URL, properties: [String: String], entries: [ArchiveEntry], headersEncrypted: Bool) {
        self.archive = archive
        self.properties = properties
        self.entries = entries
        self.headersEncrypted = headersEncrypted
    }
}
