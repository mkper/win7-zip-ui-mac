package enum Compression: Int, CaseIterable, Identifiable, Codable, Sendable {
    case store = 0, fastest = 1, fast = 3, normal = 5, maximum = 7, ultra = 9

    package var id: Int { rawValue }
}
