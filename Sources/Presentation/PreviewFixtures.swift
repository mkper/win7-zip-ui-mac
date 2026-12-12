#if DEBUG
import Arc7zApplication
import Arc7zDomain
import Arc7zLocalization
import Foundation

/// Согласованные данные для превью файлового окна и форм.
enum PreviewFixtures {
    static let folder = URL(fileURLWithPath: "/Example/Projects", isDirectory: true)
    static let destination = URL(fileURLWithPath: "/Example/Extracted", isDirectory: true)
    static let archive = folder.appendingPathComponent("Reports.7z")
    static let file = folder.appendingPathComponent("Report.txt")
    static let text = "Сводка проекта\n\nПодготовлены отчёт и исходные данные."
    static let version = FileVersion(modified: nil, size: 1_048_576, inode: nil, volume: nil)
    static let localEntries = [
        LocalEntry(url: folder.appendingPathComponent("Documents", isDirectory: true),
                   name: "Documents", isDirectory: true, isLink: false, size: nil, modified: "2026-12-12 10:30:00"),
        LocalEntry(url: archive, name: archive.lastPathComponent, isDirectory: false, isLink: false,
                   size: 1_048_576, modified: "2026-12-12 11:30:00"),
        LocalEntry(url: file, name: file.lastPathComponent, isDirectory: false, isLink: false,
                   size: 4_096, modified: "2026-12-12 11:00:00")
    ]
    static let listing = ArchiveListing(
        archive: archive, properties: ["Type": "7z", "Physical Size": "1048576"],
        entries: [
            ArchiveEntry(path: "Report.txt", rawPath: "Report.txt", isDirectory: false, size: 4_096,
                         packedSize: 2_048, modified: "2026-12-12 11:00:00", attributes: nil,
                         crc: "34AF219B", method: "LZMA2", encrypted: false, isLink: false)
        ], headersEncrypted: false
    )
    static let preview = ArchivePreview(data: Data(text.utf8), isTruncated: false)

    /// Собирает модель окна из изолированных заглушек.
    @MainActor static func browser(selectArchive: Bool = false) -> BrowserModel {
        let services = PreviewServices()
        let model = BrowserModel(dependencies: BrowserDependencies(
            workflow: ArchiveWorkflow(archives: services, workspace: services, files: services),
            fileWorkflow: FileWorkflow(archives: services, files: services),
            preferences: services, commands: services, desktop: PreviewDesktop(),
            modules: services, initialFolder: folder, home: folder.deletingLastPathComponent()
        ))
        model.primary.show(.folder(folder), rows: FileRow.local(localEntries), listing: nil,
                           password: nil, navigation: .refresh)
        if selectArchive { model.primary.selection = [archive.path] }
        return model
    }

    /// Готовит образец операции с измеримым прогрессом для формы архивации.
    @MainActor static func progress() -> ArchiveProgressRequest {
        let request = ArchiveProgressRequest(title: L10n.text("browser.creatingArchive"),
                                             archiveName: archive.lastPathComponent)
        request.progress.begin(.compressing, file: file.lastPathComponent)
        request.progress.setTotal(24 * 1024 * 1024)
        request.progress.setFiles(12)
        request.progress.setPercent(48)
        return request
    }
}
#endif
