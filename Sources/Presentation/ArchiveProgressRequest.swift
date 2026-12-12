import Arc7zApplication
import Foundation

@MainActor
final class ArchiveProgressRequest: Identifiable {
    let id = UUID()
    let title: String
    let archiveName: String
    let progress = ArchiveProgress()
    let conflicts = ArchiveConflicts()
    var hasAppeared = false

    /// Создаёт состояние окна прогресса и отдельный обработчик конфликтов для операции.
    init(title: String, archiveName: String) {
        self.title = title
        self.archiveName = archiveName
    }
}
