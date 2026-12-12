import Foundation
import XCTest
import Arc7zDomain
import Arc7zApplication
@testable import Arc7zInfrastructure

final class ArchiveEngineTests: FilesystemTestCase {
    private var engine: ArchiveEngine!
    /// Подготавливает локальные файлы теста и пропускает интеграционный сценарий при отсутствии движка.
    override func setUpWithError() throws {
        try super.setUpWithError()
        engine = ArchiveEngine(workspace: workspace, files: files, configuration: SevenZipConfiguration())
        try XCTSkipUnless(engine.executable(for: ArchiveSettings()) != nil, "Suite requires 7zz")
    }

    /// Создаёт архив из тестовых файлов, проверяет целостность и возвращает его индекс.
    private func build(_ format: ArchiveFormat, source: URL, names: [String],
                       options: ArchiveCreationOptions? = nil, password: String = "") throws -> ArchiveListing {
        let output = work.appendingPathComponent(UUID().uuidString).appendingPathExtension(format.rawValue)
        let control = OperationControl()
        let archive = try engine.create(source: source, names: names, output: output,
                                               options: options ?? .init(format: format, compression: .normal,
                                                                        hideNames: false, solid: false),
                                               password: password, control: control)
        try engine.test(archive, password: password, control: control)
        return try engine.read(archive, password: password, control: control)
    }

    /// Проверяет создание и чтение всех форматов записи, включая распаковку однофайловых потоков.
    func testEveryCreationFormatPassesEngineIntegrityCheck() throws {
        let sample = "Архиватор"
        _ = try file("source.txt", text: sample)
        for format in ArchiveFormat.allCases {
            let listing = try build(format, source: work, names: ["source.txt"])
            XCTAssertFalse(listing.entries.isEmpty, format.rawValue)
            if format.singleFile {
                let entry = try XCTUnwrap(listing.entries.first)
                XCTAssertEqual(try engine.preview(listing.archive, path: entry.path, password: nil,
                                                         control: OperationControl()).data, Data(sample.utf8))
                let destination = try directory(format.rawValue)
                _ = try engine.extract(listing, paths: [entry.path], to: destination, policy: .skip,
                                              password: nil, control: OperationControl())
                XCTAssertEqual(try String(contentsOf: destination.appendingPathComponent(entry.path), encoding: .utf8), sample)
            }
        }
    }

    /// Проверяет формат ZipCrypto и чтение зашифрованной записи с паролем.
    func testZipCryptoCreationAndPreview() throws {
        _ = try file("name.txt", text: "private")
        let options = ArchiveCreationOptions(format: .zip, compression: .normal, hideNames: false, solid: false,
                                             encryption: .zipCrypto)
        let listing = try build(.zip, source: work, names: ["name.txt"], options: options, password: "test123")
        XCTAssertTrue(listing.entries.first?.method?.contains("ZipCrypto") == true)
        let preview = try engine.preview(listing.archive, path: "name.txt", password: "test123",
                                                control: OperationControl())
        XCTAssertEqual(preview.data, Data("private".utf8))
    }

    /// Проверяет плоское извлечение и устранение дублирующей корневой папки.
    func testFlattenAndRootDeduplication() throws {
        let folder = try directory("outer")
        _ = try file("file.txt", text: "contents", in: folder)
        let listing = try build(.sevenZip, source: work, names: ["outer"])
        let flat = try directory("flat")
        _ = try engine.extract(listing, paths: [], to: flat, policy: .skip, pathMode: .flat,
                                      password: nil, control: OperationControl())
        XCTAssertTrue(files.itemExists(flat.appendingPathComponent("file.txt")))
        XCTAssertFalse(files.itemExists(flat.appendingPathComponent("outer")))
        let destination = try directory("other/outer")
        _ = try engine.extract(listing, paths: [], to: destination, policy: .skip, eliminateRoot: true,
                                      password: nil, control: OperationControl())
        XCTAssertTrue(files.itemExists(destination.appendingPathComponent("file.txt")))
        XCTAssertFalse(files.itemExists(destination.appendingPathComponent("outer")))
    }

    /// Проверяет сохранение обеих версий при переименовании существующего файла по запросу.
    func testAskConflictCanRenameExistingAndPreservesBoth() throws {
        _ = try file("file.txt", text: "new")
        let listing = try build(.zip, source: work, names: ["file.txt"])
        let dest = try directory("destination")
        let existing = try file("file.txt", text: "old", in: dest)
        let control = OperationControl(resolveConflict: { _ in .renameExisting })
        _ = try engine.extract(listing, paths: [], to: dest, policy: .ask, password: nil, control: control)
        XCTAssertEqual(try String(contentsOf: existing, encoding: .utf8), "new")
        XCTAssertEqual(try String(contentsOf: dest.appendingPathComponent("file (2).txt"), encoding: .utf8), "old")
    }

    /// Проверяет извлечение вложенного архива во временную папку и чтение его содержимого.
    func testNestedArchiveCanBeMaterializedAndRead() throws {
        _ = try file("doc.txt", text: "nested")
        let inner = try build(.zip, source: work, names: ["doc.txt"])
        let outer = try build(.sevenZip, source: work, names: [inner.archive.lastPathComponent])
        let extracted = try engine.materialize(outer, path: inner.archive.lastPathComponent,
                                                      password: nil, control: OperationControl())
        let job = try XCTUnwrap(workspace.jobFolder(containing: extracted))
        defer { try? FileManager.default.removeItem(at: job) }
        let opened = try engine.read(extracted, password: nil, control: OperationControl())
        XCTAssertEqual(opened.entries.map(\.path), ["doc.txt"])
    }

    /// Проверяет обновление существующих путей без добавления новых файлов.
    func testArchiveUpdateFreshenDoesNotAddNewFile() throws {
        let input = try directory("add")
        let original = try file("old.txt", text: "before", in: input)
        let listing = try build(.sevenZip, source: input, names: ["old.txt"])
        try Data("updated".utf8).write(to: original)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(5)], ofItemAtPath: original.path)
        _ = try file("new.txt", text: "new", in: input)
        let changed = try engine.add(source: input, names: ["old.txt", "new.txt"], listing: listing, prefix: "",
                                            password: nil, mode: .freshen, control: OperationControl())
        XCTAssertEqual(changed.entries.map(\.path), ["old.txt"])
        let preview = try engine.preview(changed.archive, path: "old.txt", password: nil, control: OperationControl())
        XCTAssertEqual(preview.data, Data("updated".utf8))
    }

    /// Проверяет область удаления при синхронизации подпапки и корня архива.
    func testSynchronizationRemovesOnlyEntriesInSelectedArchiveScope() throws {
        let source = try directory("source")
        let nested = try directory("source/sub")
        _ = try file("outside.txt", text: "outside", in: source)
        _ = try file("stale.txt", text: "stale", in: nested)
        let listing = try build(.sevenZip, source: source, names: ["outside.txt", "sub"])
        let replacement = try directory("replacement")
        _ = try file("included.txt", text: "new content", in: replacement)

        let updated = try engine.add(source: replacement, names: ["included.txt"], listing: listing,
                                            prefix: "sub", password: nil, mode: .synchronize, control: OperationControl())
        XCTAssertEqual(Set(updated.entries.map(\.path)), ["outside.txt", "sub", "sub/included.txt"])

        let rootUpdated = try engine.add(source: replacement, names: ["included.txt"], listing: updated,
                                                prefix: "", password: nil, mode: .synchronize, control: OperationControl())
        XCTAssertEqual(rootUpdated.entries.map(\.path), ["included.txt"])
    }

    /// Проверяет размеры последовательных томов и ограничение на редактирование комплекта.
    func testMultipleVolumeSizesAreApplied() throws {
        let file = work.appendingPathComponent("random.bin")
        try Data(repeating: 65, count: 65_536).write(to: file)
        let options = ArchiveCreationOptions(format: .sevenZip, compression: .store, volumeSize: ArchiveVolumeSize("8K"),
                                             additionalVolumes: [try XCTUnwrap(ArchiveVolumeSize("16K"))],
                                             hideNames: false, solid: false)
        let listing = try build(.sevenZip, source: work, names: ["random.bin"], options: options)
        let base = listing.archive.deletingPathExtension()
        XCTAssertFalse(listing.canModify)
        XCTAssertEqual(try base.appendingPathExtension("001").resourceValues(forKeys: [.fileSizeKey]).fileSize, 8192)
        XCTAssertEqual(try base.appendingPathExtension("002").resourceValues(forKeys: [.fileSizeKey]).fileSize, 16384)
    }

    /// Сравнивает SHA-256, полученный от движка, с известным значением.
    func testEngineHashUsesRequestedAlgorithm() throws {
        _ = try file("abc.txt", text: "abc")
        let result = try engine.hash(source: work, names: ["abc.txt"], method: .sha256, control: OperationControl())
        XCTAssertTrue(result.lowercased().contains("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
    }

    /// Проверяет наличие результатов сжатия и распаковки в отчёте производительности.
    func testBenchmarkReturnsCompressionAndDecompressionReport() throws {
        let control = OperationControl(settings: ArchiveSettings(threadCount: 1))
        let report = try engine.benchmark(control: control)
        XCTAssertTrue(report.contains("Compressing"))
        XCTAssertTrue(report.contains("Decompressing"))
        XCTAssertTrue(report.contains("Tot:"))
    }

    /// Проверяет переименование записи в TAR и WIM с одним образом.
    func testSingleImageWIMAndTarCanRenameEntries() throws {
        _ = try file("before.txt", text: "data")
        for format in [ArchiveFormat.tar, .wim] {
            let listing = try build(format, source: work, names: ["before.txt"])
            XCTAssertTrue(listing.canModify, format.rawValue)
            let updated = try engine.change(.rename, listing: listing, names: ["before.txt", "after.txt"],
                                                   password: nil, control: OperationControl())
            XCTAssertEqual(updated.entries.map(\.path), ["after.txt"])
        }
    }

    /// Проверяет восстановление относительной ссылки только при явном выборе режима.
    func testRestoresLinksOnlyWhenExplicitlyRequested() throws {
        _ = try file("file.txt", text: "data")
        try FileManager.default.createSymbolicLink(atPath: work.appendingPathComponent("ref").path,
                                                   withDestinationPath: "file.txt")
        let listing = try build(.sevenZip, source: work, names: ["ref", "file.txt"])
        let destination = try directory("out")
        XCTAssertThrowsError(try engine.extract(listing, paths: [], to: destination, policy: .skip,
                                                       password: nil, control: OperationControl()))
        _ = try engine.extract(listing, paths: [], to: destination, policy: .skip, restoreLinks: true,
                                      password: nil, control: OperationControl())
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: destination.appendingPathComponent("ref").path),
                       "file.txt")
    }

    /// Запускает созданный файл .command и сравнивает результат с содержимым архива.
    func testSelfExtractorWritesToChosenDirectory() throws {
        _ = try file("file.txt", text: "inside")
        let target = work.appendingPathComponent("Example archive.command")
        let options = ArchiveCreationOptions(format: .sevenZip, compression: .normal, hideNames: false, solid: false,
                                             selfExtracting: true)
        _ = try engine.create(source: work, names: ["file.txt"], output: target, options: options,
                                     password: "", control: OperationControl())
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: target.path))
        let destination = try directory("chosen folder")
        let task = Process()
        task.executableURL = target
        task.arguments = [destination.path]
        task.currentDirectoryURL = work
        let output = Pipe()
        task.standardOutput = output
        task.standardError = output
        try task.run()
        let log = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        XCTAssertEqual(task.terminationStatus, 0, String(decoding: log, as: UTF8.self))
        XCTAssertEqual(try String(contentsOf: destination.appendingPathComponent("file.txt"), encoding: .utf8), "inside")
    }
}
