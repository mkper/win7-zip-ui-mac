import Arc7zDomain
import Foundation

/// Комбинирует архивные операции и временное хранилище независимо от конкретного движка.
package struct ArchiveWorkflow: Sendable {
    package let archives: any ArchiveOperations
    package let workspace: any WorkspaceOperations
    package let files: any LocalFiles

    package init(archives: any ArchiveOperations, workspace: any WorkspaceOperations, files: any LocalFiles) {
        self.archives = archives
        self.workspace = workspace
        self.files = files
    }

    /// Копирует выбранные записи между архивами через временный каталог.
    package func copy(from source: ArchiveListing, paths: [String], prefix: String, sourcePassword: String?,
                      to destination: ArchiveListing, destinationPrefix: String, destinationPassword: String?,
                      control: OperationControl) throws -> ArchiveListing {
        try workspace.withJob { work in
            _ = try archives.extract(source, paths: paths, to: work, policy: .skip, pathMode: .full,
                                     eliminateRoot: false, restoreLinks: false, password: sourcePassword, control: control)
            let folder = prefix.isEmpty ? work : work.appendingPathComponent(prefix, isDirectory: true)
            let names = try files.entries(in: folder, flat: false, control: control).map(\.name)
            return try archives.add(source: folder, names: names, listing: destination, prefix: destinationPrefix,
                                    password: destinationPassword, mode: .add, control: control)
        }
    }

    /// Готовит копию записи и снимок версии архива для внешнего редактора.
    package func prepareEdit(_ listing: ArchiveListing, path: String, password: String?,
                             control: OperationControl) throws -> (URL, FileVersion) {
        let version = try files.version(of: listing.archive)
        let editable = try archives.materialize(listing, path: path, password: password, control: control)
        return (editable, version)
    }

    /// Записывает правку, если с момента открытия исходный архив сохранил свою версию.
    package func saveEdit(_ file: URL, basedOn version: FileVersion, to listing: ArchiveListing, prefix: String,
                          password: String?, control: OperationControl) throws -> ArchiveListing {
        guard try files.version(of: listing.archive) == version else {
            throw ArchiveError(key: "browser.theArchiveChangedAfterTheFileWasOpened", detail: listing.archive.path)
        }
        return try archives.add(source: file.deletingLastPathComponent(), names: [file.lastPathComponent],
                                listing: listing, prefix: prefix, password: password, mode: .add, control: control)
    }
}
