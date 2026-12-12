import Arc7zDomain
import Foundation

/// Проверяет пакетные операции до передачи данных файловым адаптерам.
package struct FileWorkflow: Sendable {
    private let archives: any ArchiveOperations
    private let files: any LocalFiles

    package init(archives: any ArchiveOperations, files: any LocalFiles) {
        self.archives = archives
        self.files = files
    }

    /// Проверяет все пути до начала копирования или перемещения.
    package func transfer(_ items: [URL], to destination: URL, move: Bool,
                          policy: ConflictPolicy, control: OperationControl) throws {
        let destinationPath = files.canonicalURL(destination).path
        for source in items {
            let target = destination.appendingPathComponent(source.lastPathComponent)
            let path = files.canonicalURL(source).path
            guard destinationPath != path, !destinationPath.hasPrefix(path + "/") else {
                throw ArchiveError(key: "browser.aFolderCannotBePlacedInsideItself", detail: source.path)
            }
            guard files.canonicalURL(target).path != path else {
                throw ArchiveError(key: "browser.theSourceAndDestinationAreTheSame", detail: target.path)
            }
        }
        control.progress?.begin(.savingFiles)
        for source in items {
            try control.check()
            _ = try files.place(source, in: destination, policy: policy, flatten: false, move: move, control: control)
        }
    }

    /// Группирует выбранные файлы по рабочим каталогам движка.
    package func hash(_ input: [URL], method: HashMethod, control: OperationControl) throws -> String {
        let groups = Dictionary(grouping: input) { $0.deletingLastPathComponent() }
        return try groups.sorted { $0.key.path < $1.key.path }.map { (source, files) in
            try archives.hash(source: source, names: files.map(\.lastPathComponent), method: method, control: control)
        }.joined(separator: "\n")
    }
}
