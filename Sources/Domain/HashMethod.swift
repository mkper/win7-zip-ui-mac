package enum HashMethod: String, CaseIterable, Identifiable, Sendable {
    case crc32 = "CRC32", crc64 = "CRC64", sha256 = "SHA256", sha1 = "SHA1", md5 = "MD5"
    case sha384 = "SHA384", sha512 = "SHA512", sha3 = "SHA3-256", xxh64 = "XXH64", blake2sp = "BLAKE2SP"
    package var id: String { rawValue }
}
