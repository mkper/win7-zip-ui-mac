import Arc7zApplication
import Arc7zDomain
import Arc7zInfrastructure
import Foundation
import XCTest

final class ApplicationWorkflowTests: FilesystemTestCase {
    /// Проверяет весь набор до записи первого файла, если один из путей конфликтует.
    func testTransferValidatesAllItemsBeforeWriting() throws {
        let source = try file("independent.txt", text: "preserve")
        let parent = try directory("contained")
        let destination = try directory("contained/child")
        let archive = ArchiveEngine(workspace: workspace, files: files, configuration: SevenZipConfiguration())
        let workflow = FileWorkflow(archives: archive, files: files)

        XCTAssertThrowsError(try workflow.transfer([source, parent], to: destination, move: true,
                                                   policy: .skip, control: OperationControl()))
        XCTAssertTrue(files.itemExists(source))
        XCTAssertFalse(files.itemExists(destination.appendingPathComponent(source.lastPathComponent)))
    }
}
