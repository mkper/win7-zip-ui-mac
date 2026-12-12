package enum ArchivePathMode: String, CaseIterable, Identifiable, Sendable {
    case full, flat

    package var id: String { rawValue }
}
