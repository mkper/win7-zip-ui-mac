package enum ArchiveFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case sevenZip = "7z"
    case zip, tar, gzip = "gz", bzip2 = "bz2", xz, wim

    package var id: String { rawValue }
    package var singleFile: Bool { [.gzip, .bzip2, .xz].contains(self) }
    package var supportsEncryption: Bool { self == .sevenZip || self == .zip }
}
