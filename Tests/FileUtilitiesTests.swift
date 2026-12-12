import Foundation
import XCTest
import Arc7zDomain
import Arc7zApplication
import Arc7zLocalization
@testable import Arc7zInfrastructure

final class FileUtilitiesTests: FilesystemTestCase {
    /// Проверяет побайтовое восстановление после разрезания и ошибки при конфликте с готовыми частями.
    func testSplitAndJoinPreservesBytesAndRejectsExistingParts() throws {
        let input = try file("data.txt", text: "abcdefgh")
        let control = OperationControl()
        let parts = try files.split(input, into: work, size: 3, control: control)
        XCTAssertEqual(try parts.map { try Data(contentsOf: $0).count }, [3, 3, 2])
        let destination = try directory("combined")
        let output = try files.join(parts[0], into: destination, control: control)
        XCTAssertEqual(try Data(contentsOf: output), try Data(contentsOf: input))
        XCTAssertThrowsError(try files.split(input, into: work, size: 3, control: control))
        XCTAssertThrowsError(try files.join(parts[0], into: destination, control: control))
    }

    /// Проверяет отказ при пропуске тома до записи итогового файла.
    func testJoinRejectsMissingVolumeBeforeWriting() throws {
        let first = try file("data.001", text: "first")
        _ = try file("data.003", text: "third")
        let destination = try directory("out")
        XCTAssertThrowsError(try files.join(first, into: destination, control: OperationControl()))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: destination.path), [])
    }

    /// Проверяет запись и чтение манифеста SHA-256 и обнаружение изменившегося файла.
    func testSha256ManifestRoundTripAndChangedContent() throws {
        let a = try file("A B.txt", text: "abc")
        let output = work.appendingPathComponent("files.sha256")
        let control = OperationControl()
        try files.writeChecksums([a], output: output, control: control)
        XCTAssertEqual(try files.verifyChecksums(output, control: control), [L10n.text("fileTools.matches", "A B.txt")])
        try Data("different".utf8).write(to: a)
        XCTAssertEqual(try files.verifyChecksums(output, control: control), [L10n.text("fileTools.checksumMismatch", "A B.txt")])
    }

    /// Проверяет отказ манифеста со ссылкой на путь вне своего каталога.
    func testSha256ManifestRejectsPathsOutsideDirectory() throws {
        let file = try file("invalid.sha256", text: String(repeating: "0", count: 64) + "  ../outside\n")
        XCTAssertThrowsError(try files.verifyChecksums(file, control: OperationControl()))
    }

    /// Проверяет точное смещение первого байтового отличия.
    func testBinaryComparisonReturnsFirstChangedOffset() throws {
        let control = OperationControl()
        let a = try file("a", text: "1234")
        let b = try file("b", text: "123X")
        let c = try file("c", text: "12345")
        XCTAssertEqual(try files.firstDifference(a, b, control: control), 3)
        XCTAssertEqual(try files.firstDifference(a, c, control: control), 4)
        XCTAssertNil(try files.firstDifference(a, a, control: control))
    }

    /// Проверяет запись, чтение и удаление комментария Finder.
    func testFinderCommentRoundTrip() throws {
        let a = try file("a", text: "text")
        XCTAssertEqual(try files.comment(of: a), "")
        try files.setComment("Проверка", for: a)
        XCTAssertEqual(try files.comment(of: a), "Проверка")
        try files.setComment("", for: a)
        XCTAssertEqual(try files.comment(of: a), "")
    }

    /// Проверяет обнаружение атомарной замены файла архива.
    func testFileVersionDetectsArchiveReplacement() throws {
        let archive = try file("file.7z", text: "first")
        let version = try files.version(of: archive)
        XCTAssertEqual(try files.version(of: archive), version)
        try Data("changed archive".utf8).write(to: archive, options: .atomic)
        XCTAssertNotEqual(try files.version(of: archive), version)
    }

    /// Проверяет вывод относительных путей во вложенных папках в плоском режиме.
    func testFlatListingIncludesRelativePaths() throws {
        let child = try directory("sub")
        _ = try file("doc.txt", text: "text", in: child)
        let flat = try files.entries(in: work, flat: true, control: OperationControl())
        let ordinary = try files.entries(in: work, control: OperationControl())
        XCTAssertTrue(flat.contains { $0.name == "sub/doc.txt" })
        XCTAssertEqual(ordinary.map(\.name), ["sub"])
    }
}
