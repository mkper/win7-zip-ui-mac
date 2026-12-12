import Arc7zApplication
import Foundation

package final class DiskWorkspace: WorkspaceOperations, @unchecked Sendable {
    private let temporaryRoot: URL
    private let manager: FileManager

    package init(root: URL, manager: FileManager = .default) {
        temporaryRoot = root
        self.manager = manager
    }

    package func discardJob(_ url: URL) {
        try? manager.removeItem(at: url)
    }

    /// Находит принадлежащий приложению временный каталог операции, содержащий указанный файл.
    package func jobFolder(containing url: URL) -> URL? {
        var parent = url.deletingLastPathComponent()
        while parent.path.hasPrefix(temporaryRoot.path + "/") {
            if parent.deletingLastPathComponent().path == temporaryRoot.path,
               parent.lastPathComponent.hasPrefix("job-") { return parent }
            parent = parent.deletingLastPathComponent()
        }
        return nil
    }

    /// Удаляет старые временные каталоги операций, которые не используются текущим сеансом.
    package func clearOldJobs(excluding protected: Set<URL>, control: OperationControl) throws -> Int {
        guard manager.fileExists(atPath: temporaryRoot.path) else { return 0 }
        var count = 0
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        for job in try manager.contentsOfDirectory(at: temporaryRoot, includingPropertiesForKeys: nil) where job.lastPathComponent.hasPrefix("job-") && !protected.contains(job) {
            try control.check()
            guard UUID(uuidString: String(job.lastPathComponent.dropFirst(4))) != nil else { continue }
            let values = try job.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey])
            if values.isDirectory == true, values.isSymbolicLink != true,
               let modified = values.contentModificationDate, modified < cutoff {
                try manager.removeItem(at: job)
                count += 1
            }
        }
        return count
    }

    /// Создаёт отдельный каталог операции со случайным идентификатором.
    package func createJob() throws -> URL {
        let job = temporaryRoot.appendingPathComponent("job-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: job, withIntermediateDirectories: true)
        return job
    }
}
