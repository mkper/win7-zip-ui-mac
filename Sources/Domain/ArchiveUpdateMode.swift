package enum ArchiveUpdateMode: String, CaseIterable, Identifiable, Sendable {
    case add, update, freshen, synchronize

    package var id: String { rawValue }
}
