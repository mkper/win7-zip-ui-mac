import Foundation

extension ArchiveProgress {
    package struct Snapshot: Sendable {
        package let phase: Phase
        package let percent: Int?
        package let file: String?
        package let bytesPerSecond: Double?
        package let secondsRemaining: Double?
        package let elapsed: TimeInterval
        package let paused: Bool
        package let total: Double?
        package let processed: Double?
        package let files: Int?
    }
}
