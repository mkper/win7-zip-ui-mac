package enum SevenZipCommand: String, CaseIterable, Identifiable, Sendable {
    case add = "a", list = "l", extract = "x", preview, test = "t", rename = "rn", delete = "d"
    case hash = "h", benchmark = "b"

    package var id: String { rawValue }
}
