import Foundation

package protocol WorkspaceOperations: Sendable {
    func createJob() throws -> URL
    func discardJob(_ url: URL)
    func jobFolder(containing url: URL) -> URL?
    func clearOldJobs(excluding protected: Set<URL>, control: OperationControl) throws -> Int
}

extension WorkspaceOperations {
    /// Выполняет операцию во временной папке и освобождает её при любом исходе.
    package func withJob<Value>(_ body: (URL) throws -> Value) throws -> Value {
        let folder = try createJob()
        defer { discardJob(folder) }
        return try body(folder)
    }
}
