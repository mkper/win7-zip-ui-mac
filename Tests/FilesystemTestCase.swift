import Arc7zInfrastructure
import Foundation
import XCTest

class FilesystemTestCase: XCTestCase {
    var work: URL!
    var workspace: DiskWorkspace!
    var files: FileUtilities!

    /// Создаёт изолированный каталог с уникальным именем в локальных тестовых данных.
    override func setUpWithError() throws {
        work = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
            .appendingPathComponent(".tmp/tests/fixtures/\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        workspace = DiskWorkspace(root: work.appendingPathComponent(".jobs", isDirectory: true))
        files = FileUtilities(workspace: workspace)
    }

    /// Удаляет каталог теста и его файлы после выполнения сценария.
    override func tearDownWithError() throws {
        if let work { try FileManager.default.removeItem(at: work) }
    }

    /// Создаёт каталог по относительному пути в тестовых данных.
    func directory(_ name: String) throws -> URL {
        let path = work.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
        return path
    }

    /// Записывает текстовый файл и отказывается заменять существующий объект.
    func file(_ name: String, text: String, in folder: URL? = nil) throws -> URL {
        let path = (folder ?? work).appendingPathComponent(name)
        try Data(text.utf8).write(to: path, options: .withoutOverwriting)
        return path
    }
}
