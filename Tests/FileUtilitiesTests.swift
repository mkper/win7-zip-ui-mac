import Foundation
import XCTest
@testable import Arc7zCore

class FilesystemTestCase: XCTestCase {
    var work: URL!

    /// Создаёт изолированный каталог с уникальным именем в локальных тестовых данных.
    override func setUpWithError() throws {
        work = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
            .appendingPathComponent(".tmp/tests/fixtures/\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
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

final class FileUtilitiesTests: FilesystemTestCase {
    /// Проверяет побайтовое восстановление после разрезания и ошибки при конфликте с готовыми частями.
    func testSplitAndJoinPreservesBytesAndRejectsExistingParts() throws {
        let input = try file("data.txt", text: "abcdefgh")
        let control = OperationControl()
        let parts = try FileUtilities.split(input, into: work, size: 3, control: control)
        XCTAssertEqual(try parts.map { try Data(contentsOf: $0).count }, [3, 3, 2])
        let destination = try directory("combined")
        let output = try FileUtilities.join(parts[0], into: destination, control: control)
        XCTAssertEqual(try Data(contentsOf: output), try Data(contentsOf: input))
        XCTAssertThrowsError(try FileUtilities.split(input, into: work, size: 3, control: control))
        XCTAssertThrowsError(try FileUtilities.join(parts[0], into: destination, control: control))
    }

    /// Проверяет отказ при пропуске тома до записи итогового файла.
    func testJoinRejectsMissingVolumeBeforeWriting() throws {
        let first = try file("data.001", text: "first")
        _ = try file("data.003", text: "third")
        let destination = try directory("out")
        XCTAssertThrowsError(try FileUtilities.join(first, into: destination, control: OperationControl()))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: destination.path), [])
    }

    /// Проверяет запись и чтение манифеста SHA-256 и обнаружение изменившегося файла.
    func testSha256ManifestRoundTripAndChangedContent() throws {
        let a = try file("A B.txt", text: "abc")
        let output = work.appendingPathComponent("files.sha256")
        let control = OperationControl()
        try FileUtilities.writeChecksums([a], output: output, control: control)
        XCTAssertEqual(try FileUtilities.verifyChecksums(output, control: control), ["A B.txt — совпадает"])
        try Data("different".utf8).write(to: a)
        XCTAssertEqual(try FileUtilities.verifyChecksums(output, control: control), ["A B.txt — контрольная сумма отличается"])
    }

    /// Проверяет отказ манифеста со ссылкой на путь вне своего каталога.
    func testSha256ManifestRejectsPathsOutsideDirectory() throws {
        let file = try file("invalid.sha256", text: String(repeating: "0", count: 64) + "  ../outside\n")
        XCTAssertThrowsError(try FileUtilities.verifyChecksums(file, control: OperationControl()))
    }

    /// Проверяет точное смещение первого байтового отличия.
    func testBinaryComparisonReturnsFirstChangedOffset() throws {
        let control = OperationControl()
        let a = try file("a", text: "1234")
        let b = try file("b", text: "123X")
        let c = try file("c", text: "12345")
        XCTAssertEqual(try FileUtilities.firstDifference(a, b, control: control), 3)
        XCTAssertEqual(try FileUtilities.firstDifference(a, c, control: control), 4)
        XCTAssertNil(try FileUtilities.firstDifference(a, a, control: control))
    }

    /// Проверяет запись, чтение и удаление комментария Finder.
    func testFinderCommentRoundTrip() throws {
        let a = try file("a", text: "text")
        XCTAssertEqual(try FileUtilities.comment(of: a), "")
        try FileUtilities.setComment("Проверка", for: a)
        XCTAssertEqual(try FileUtilities.comment(of: a), "Проверка")
        try FileUtilities.setComment("", for: a)
        XCTAssertEqual(try FileUtilities.comment(of: a), "")
    }

    /// Проверяет обнаружение атомарной замены файла архива.
    func testFileVersionDetectsArchiveReplacement() throws {
        let archive = try file("file.7z", text: "first")
        let version = try FileVersion(archive)
        XCTAssertEqual(try FileVersion(archive), version)
        try Data("changed archive".utf8).write(to: archive, options: .atomic)
        XCTAssertNotEqual(try FileVersion(archive), version)
    }

    /// Проверяет вывод относительных путей во вложенных папках в плоском режиме.
    func testFlatListingIncludesRelativePaths() throws {
        let child = try directory("sub")
        _ = try file("doc.txt", text: "text", in: child)
        let flat = try FileRow.directory(work, flat: true, control: OperationControl())
        let ordinary = try FileRow.directory(work, control: OperationControl())
        XCTAssertTrue(flat.contains { $0.name == "sub/doc.txt" })
        XCTAssertEqual(ordinary.map(\.name), ["sub"])
    }
}
