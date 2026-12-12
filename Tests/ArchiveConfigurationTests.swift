import Foundation
import XCTest
import Arc7zDomain
import Arc7zApplication
@testable import Arc7zInfrastructure
@testable import Arc7zLocalization
@testable import Arc7zPresentation

final class ArchiveConfigurationTests: XCTestCase {
    /// Проверяет поиск корня проекта для трёх каталогов сборки, пакета в корне проекта и тестового процесса.
    func testProjectFolderFromBuildOutputAndStandaloneBundle() {
        let working = URL(filePath: FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)
        let project = working.appendingPathComponent(".tmp/example", isDirectory: true)
        for platform in ["macos-arm64", "macos-x86_64", "macos-universal"] {
            let bundle = project.appendingPathComponent("out/bin/\(platform)/Arc7z.app")
            XCTAssertEqual(ApplicationPaths.projectFolder(for: bundle, workingDirectory: working)?.path, project.path)
        }
        let standalone = project.appendingPathComponent("Arc7z.app")
        XCTAssertNil(ApplicationPaths.projectFolder(for: standalone, workingDirectory: working))
        XCTAssertEqual(ApplicationPaths.projectFolder(for: working.appendingPathComponent("Arc7z.app"),
                                                   workingDirectory: working)?.path, working.path)
        let xctest = project.appendingPathComponent("Arc7zTests.xctest")
        XCTAssertEqual(ApplicationPaths.projectFolder(for: xctest, workingDirectory: working)?.path, working.path)
    }

    /// Проверяет изоляцию хранилища установленной копии от рабочего каталога проекта.
    func testInstalledCopyUsesUserApplicationSupport() {
        let working = URL(filePath: FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)
        let install = working.appendingPathComponent(".tmp/example/Applications/Arc7z.app")
        let support = working.appendingPathComponent(".tmp/example/Library/Application Support", isDirectory: true)
        let project = ApplicationPaths.projectFolder(for: install, workingDirectory: working)
        XCTAssertEqual(ApplicationPaths.workFolder(for: project, applicationSupport: support).path,
                       support.appendingPathComponent("local.arc7z.filemanager").path)
        XCTAssertEqual(ApplicationPaths.workFolder(for: working, applicationSupport: support).path,
                       working.appendingPathComponent(".tmp/archive-work").path)
    }

    /// Проверяет шкалу размеров от Bytes до PB и формат суммы.
    func testHumanReadableSizesAcrossUnits() {
        for (power, unit) in ["Bytes", "KB", "MB", "GB", "TB", "PB"].enumerated() {
            XCTAssertEqual(FileRow.formattedSize(Int64(1) << (10 * power)), "1\u{00a0}" + unit)
        }
        XCTAssertEqual(FileRow.formattedSize(1536, locale: Locale(identifier: "ru_RU")), "1,5\u{00a0}KB")
        XCTAssertEqual(FileRow.formattedSize(1536, locale: Locale(identifier: "en_US")), "1.5\u{00a0}KB")
        XCTAssertEqual(FileRow.formattedSize(nil), "—")
        XCTAssertEqual(FileRow.formattedTotalSize([512, 512]), "1\u{00a0}KB")
    }

    /// Проверяет выбор перевода, форматирование аргументов и резервный язык.
    func testLocalizationCatalogs() {
        let russian = L10n.Catalog(language: "ru", locale: Locale(identifier: "ru_RU"))
        let english = L10n.Catalog(language: "en", locale: Locale(identifier: "en_US"))
        XCTAssertEqual(russian.text("menu.openArchive"), "Открыть архив…")
        XCTAssertEqual(english.text("menu.openArchive"), "Open Archive…")
        XCTAssertEqual(english.text("browser.archivesTested", arguments: [1_234]), "Archives tested: 1,234. No errors found.")
        XCTAssertEqual(russian.text("file.modificationDate", arguments: ["2026", "12", "11"]), "11.12.2026")
        XCTAssertEqual(english.text("file.modificationDate", arguments: ["2026", "12", "11"]), "12/11/2026")
        XCTAssertEqual(L10n.Catalog(language: "unknown").text("menu.openArchive"), russian.text("menu.openArchive"))
    }

    /// Проверяет чтение старых настроек вида и запись стабильного идентификатора.
    func testSavedViewModeSurvivesLocalization() throws {
        let legacy = Data(#"{"viewMode":"Мелкие значки","autoRefresh":false,"toolbar":true,"toolbarLabels":true,"largeButtons":false,"favorites":[],"folderHistory":[]}"#.utf8)
        let preferences = try JSONDecoder().decode(BrowserPreferences.self, from: legacy)
        XCTAssertEqual(preferences.viewMode, .smallIcons)
        XCTAssertEqual(try JSONEncoder().encode(preferences.viewMode), Data(#""smallIcons""#.utf8))
    }

    /// Проверяет допустимые последовательности размеров томов, дробные значения и ошибки ввода.
    func testVolumeSeriesWithDecimalAndSpaces() throws {
        XCTAssertEqual(ArchiveVolumeSize.series("1,5 MB 2M  4096")?.map(\.bytes), [1_572_864, 2_097_152, 4096])
        XCTAssertEqual(ArchiveVolumeSize.series(" \t")?.count, 0)
        XCTAssertNil(ArchiveVolumeSize.series("1M/2M"))
        XCTAssertNil(ArchiveVolumeSize.series("1M2M"))
        XCTAssertNil(ArchiveVolumeSize.series("1/2M"))
        XCTAssertNil(ArchiveVolumeSize.series("0"))
        XCTAssertNil(ArchiveVolumeSize.series("99999999999999TB"))
    }

    /// Проверяет передачу параметров метода, контейнера и ресурсов в аргументах 7‑Zip.
    func testCreationArgumentsKeepCodecAndContainerOptionsDistinct() throws {
        let volumes = try XCTUnwrap(ArchiveVolumeSize.series("1M 2M"))
        let options = ArchiveCreationOptions(
            format: .sevenZip, compression: .fastest, method: .lzma2, dictionarySize: 128 * 1024,
            volumeSize: volumes[0], additionalVolumes: [volumes[1]], hideNames: true, solid: true,
            wordSize: 32, solidSize: ArchiveVolumeSize("3M"), threads: 4,
            memoryLimit: ArchiveVolumeSize("256M"), sharedFiles: true, storeHardLinks: true
        )
        let args = try options.arguments(hasPassword: true)
        for expected in ["-m0=LZMA2:d=128k:fb=32", "-ms=3145728b", "-v1048576b", "-v2097152b",
                         "-mmemuse=268435456b", "-mmt4", "-snh", "-ssw", "-mhe=on", "-p"] {
            XCTAssertTrue(args.contains(expected), expected)
        }
        XCTAssertFalse(args.contains("-mem=ZipCrypto"))
    }

    /// Проверяет отказ при несовместимом словаре или размере слова.
    func testRejectUnsupportedDictionaryAndWordSize() {
        let invalid = ArchiveCreationOptions(format: .zip, compression: .normal, method: .deflate,
                                             dictionarySize: 131_072, hideNames: false, solid: false)
        XCTAssertThrowsError(try invalid.arguments(hasPassword: false))
        let tooLong = ArchiveCreationOptions(format: .sevenZip, compression: .normal, method: .lzma,
                                             hideNames: false, solid: false, wordSize: 500)
        XCTAssertThrowsError(try tooLong.arguments(hasPassword: false))
    }

    /// Проверяет генерацию аргументов ZipCrypto и режимов обновления архива.
    func testZipCryptoAndModes() throws {
        let zip = ArchiveCreationOptions(format: .zip, compression: .store, hideNames: true, solid: false,
                                         encryption: .zipCrypto)
        XCTAssertTrue(try zip.arguments(hasPassword: true).contains("-mem=ZipCrypto"))
        XCTAssertFalse(try zip.arguments(hasPassword: true).contains("-mhe=on"))
        XCTAssertEqual(ArchiveUpdateMode.freshen.arguments, ["-up1q1r0x1y2z1w2"])
        XCTAssertTrue(ArchiveUpdateMode.synchronize.arguments[0].contains("q0"))
    }

    /// Проверяет совместимость с прежней схемой настроек и ограничения дополнительных ключей.
    func testSettingsDecodePreviousVersionAndRejectUnsafeFlags() throws {
        let legacy = """
        {"executablePath":"","format":"7z","compression":5,"solid":true,"hideNames":true,
         "conflicts":"skip","threadCount":2,"commandOptions":{}}
        """
        var settings = try JSONDecoder().decode(ArchiveSettings.self, from: Data(legacy.utf8))
        XCTAssertEqual(settings.browserPreferences.viewMode, .details)
        XCTAssertEqual(try settings.options(for: .add), ["-mmt2"])
        settings.setOptions("-spf", for: .extract)
        XCTAssertThrowsError(try settings.options(for: .extract))
        settings.setOptions("-mmt3 -bt", for: .extract)
        XCTAssertEqual(try settings.options(for: .extract), ["-mmt3", "-bt"])
    }

    /// Проверяет подстановочные символы, экранирование и независимость маски от регистра.
    func testWildcardEscapesMetacharactersAndIgnoresCase() throws {
        let regex = try FileMask.expression("file(?)?.TXT")
        /// Проверяет, совпадает ли имя с выражением маски на всём его диапазоне.
        func matches(_ value: String) -> Bool {
            regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) != nil
        }
        XCTAssertTrue(matches("file(1)а.txt"))
        XCTAssertFalse(matches("file12.txt"))
        XCTAssertFalse(matches("prefix-file(1)а.txt"))
    }

    /// Проверяет перестановку повторного адреса и ограничение длины истории.
    func testFolderHistoryMovesRepeatedFoldersAndKeepsBound() {
        var preferences = BrowserPreferences()
        for index in 0..<40 { preferences.rememberFolder("/folder\(index)") }
        preferences.rememberFolder("/folder20")
        XCTAssertEqual(preferences.folderHistory.count, 32)
        XCTAssertEqual(preferences.folderHistory.first, "/folder20")
        XCTAssertEqual(Set(preferences.folderHistory).count, 32)
    }

    /// Проверяет чтение консольного прогресса, имя файла и число файлов на границах порций данных.
    func testProgressParsesChunkedNamesAndCounts() {
        let monitor = ArchiveProgress()
        var reader = SevenZipProgressReader(progress: monitor, phase: .compressing)
        reader.consume(Data("Creating archive: test.7z\n+ до".utf8))
        reader.consume(Data("кумент.txt\n 34% 2\u{8}  90% 4\u{8}".utf8))
        XCTAssertEqual(monitor.snapshot.percent, 90)
        XCTAssertEqual(monitor.snapshot.files, 4)
        XCTAssertEqual(monitor.snapshot.file, "документ.txt")
        monitor.setPaused(true)
        XCTAssertTrue(monitor.snapshot.paused)
        monitor.setPaused(false)
        XCTAssertFalse(monitor.snapshot.paused)
        monitor.begin(.complete)
        XCTAssertEqual(monitor.snapshot.percent, 100)
    }

    /// Проверяет применение одного решения ко всем конфликтам и отмену ожидания.
    func testConflictResolverRemembersChoiceAndCanBeCancelled() throws {
        let resolver = ArchiveConflicts()
        let sample = URL(fileURLWithPath: "example.txt")
        let first = try resolver.ask(sample) { resolver.choose(.renameExisting, applyToAll: true) }
        XCTAssertEqual(first, .renameExisting)
        let subsequent = try resolver.ask(sample) { XCTFail("A remembered choice should avoid a second prompt") }
        XCTAssertEqual(subsequent, .renameExisting)
        let cancelling = ArchiveConflicts()
        XCTAssertThrowsError(try cancelling.ask(sample) { cancelling.cancel() }) {
            XCTAssertTrue($0 is CancellationError)
        }
    }
}
