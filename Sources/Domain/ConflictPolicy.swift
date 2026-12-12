package enum ConflictPolicy: String, CaseIterable, Identifiable, Codable, Sendable {
    case skip, rename, replace, ask, renameExisting

    package var id: String { rawValue }
}
