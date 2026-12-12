import Arc7zApplication
import Arc7zDomain
import Arc7zInfrastructure
import Arc7zPluginAPI
import Foundation
import XCTest

final class ModuleTests: FilesystemTestCase {
    /// Создаёт исполняемую тестовую программу рядом с манифестом.
    private func module(in folder: URL, version: Int = Arc7zModuleAPI.version,
                        executable: String = "tool", script: String) throws -> URL {
        let tool = try file("tool", text: "#!/bin/sh\n" + script, in: folder)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        let descriptor = Arc7zModuleManifest(apiVersion: version, id: "tests.selection", title: "Selection",
                                              executable: executable, commands: [.init(id: "report", title: "Report")])
        let url = folder.appendingPathComponent("module.json")
        try JSONEncoder().encode(descriptor).write(to: url)
        return url
    }

    /// Устанавливает модуль, запускает его со штатным запросом и сохраняет отключение в реестре.
    func testInstallRunAndRemoveExecutableModule() throws {
        let bundle = try directory("plugin")
        let input = try file("chosen.txt", text: "contents")
        let manifest = try module(in: bundle, script: #"""
            request=$(/bin/cat)
            command=$(printf '%s' "$request" | /usr/bin/plutil -extract commandID raw -o - -)
            path=$(printf '%s' "$request" | /usr/bin/plutil -extract paths.0 raw -o - -)
            [ "$command" = report ] && [ "${path##*/}" = chosen.txt ] || exit 9
            printf '%s' '{"message":"received selection"}'
            """#)
        let state = try directory("state")
        let registry = ExecutableModules(root: state, workspace: workspace)
        let modules = try registry.install(from: manifest)
        XCTAssertEqual(modules.flatMap(\.commands).map(\.id), ["report"])

        let reopened = ExecutableModules(root: state, workspace: workspace)
        XCTAssertEqual(try reopened.installed(), modules)
        XCTAssertEqual(try reopened.run(moduleID: modules[0].id, commandID: "report", files: [input],
                                        control: OperationControl()).message, "received selection")
        XCTAssertTrue(try reopened.remove(id: modules[0].id).isEmpty)
        XCTAssertTrue(try registry.installed().isEmpty)
        XCTAssertThrowsError(try reopened.run(moduleID: modules[0].id, commandID: "report", files: [],
                                             control: OperationControl()))
    }

    /// Отклоняет неподдерживаемую версию и исполняемый файл за пределами манифеста.
    func testRejectsUnsupportedVersionAndExecutableOutsideManifestDirectory() throws {
        let registry = ExecutableModules(root: work, workspace: workspace)
        let unsupported = try module(in: directory("unsupported"), version: 2, script: "exit 0")
        XCTAssertThrowsError(try registry.install(from: unsupported)) {
            XCTAssertEqual(($0 as? ArchiveError)?.localizationKey, "modules.unsupportedVersion")
        }
        let invalid = try module(in: directory("invalid"), executable: "../unsupported/tool", script: "exit 0")
        XCTAssertThrowsError(try registry.install(from: invalid)) {
            XCTAssertEqual(($0 as? ArchiveError)?.localizationKey, "modules.invalidExecutable")
        }
        XCTAssertTrue(try registry.installed().isEmpty)
    }

    /// Завершает зависший процесс и удаляет его рабочий каталог.
    func testModuleTimeoutCleansWorkspace() throws {
        let manifest = try module(in: directory("slow"), script: "exec /bin/sleep 5")
        let registry = ExecutableModules(root: work, workspace: workspace, timeout: 0.05)
        let descriptor = try XCTUnwrap(registry.install(from: manifest).first)
        XCTAssertThrowsError(try registry.run(moduleID: descriptor.id, commandID: "report", files: [],
                                             control: OperationControl())) {
            XCTAssertEqual(($0 as? ArchiveError)?.localizationKey, "modules.timeout")
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: work.appendingPathComponent(".jobs").path), [])
    }
}
