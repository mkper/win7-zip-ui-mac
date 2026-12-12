package enum ArchiveEncryption: String, CaseIterable, Identifiable, Sendable {
    case aes256 = "AES256", zipCrypto = "ZipCrypto"
    package var id: String { rawValue }
}
