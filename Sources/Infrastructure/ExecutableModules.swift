import Arc7zApplication
import Arc7zDomain
import Arc7zPluginAPI
import Darwin
import Foundation

/// Реестр явно подключённых модулей и адаптер версионированного протокола JSON.
package final class ExecutableModules: ModuleRegistry, @unchecked Sendable {

    private let workspace: any WorkspaceOperations
    private let registry: URL
    private let lock = NSLock()
    private let timeout: TimeInterval
    private let responseLimit = 1_048_576

    package init(root: URL, workspace: any WorkspaceOperations, timeout: TimeInterval = 30) {
        registry = root.appendingPathComponent("modules.json")
        self.workspace = workspace
        self.timeout = timeout
    }

    /// Возвращает зарегистрированные манифесты в порядке добавления.
    package func installed() throws -> [Arc7zModuleManifest] {
        try lock.withLock { try registrations().map(\.manifest) }
    }

    /// Проверяет манифест и обновляет запись, если пользователь повторно выбрал тот же файл.
    package func install(from manifest: URL) throws -> [Arc7zModuleManifest] {
        let source = manifest.resolvingSymlinksInPath()
        let descriptor: Arc7zModuleManifest
        do {
            descriptor = try JSONDecoder().decode(Arc7zModuleManifest.self, from: read(source, limit: 65_536))
        } catch {
            throw ArchiveError(key: "modules.invalidManifest", detail: source.path)
        }
        if descriptor.apiVersion != Arc7zModuleAPI.version {
            throw ArchiveError(key: "modules.unsupportedVersion", arguments: [String(descriptor.apiVersion)])
        }
        guard Self.validIdentifier(descriptor.id), !descriptor.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !descriptor.commands.isEmpty, descriptor.commands.count <= 64,
              Set(descriptor.commands.map(\.id)).count == descriptor.commands.count,
              descriptor.commands.allSatisfy({ Self.validIdentifier($0.id) && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw ArchiveError(key: "modules.invalidManifest", detail: source.path)
        }
        let registration = Registration(manifest: descriptor, origin: source)
        _ = try executable(for: registration)
        return try lock.withLock {
            var items = try registrations()
            if let index = items.firstIndex(where: { $0.manifest.id == descriptor.id }) {
                guard items[index].origin == source else {
                    throw ArchiveError(key: "modules.duplicateIdentifier", arguments: [descriptor.id])
                }
                items[index] = registration
            } else {
                items.append(registration)
            }
            return try save(items)
        }
    }

    /// Убирает запись из реестра и сохраняет файлы стороннего модуля на месте.
    package func remove(id: String) throws -> [Arc7zModuleManifest] {
        try lock.withLock { try save(registrations().filter { $0.manifest.id != id }) }
    }

    /// Выполняет зарегистрированную команду в отдельном процессе и проверяет её ответ.
    package func run(moduleID: String, commandID: String, files: [URL],
                     control: OperationControl) throws -> Arc7zModuleResponse {
        let registration = try lock.withLock {
            guard let item = try registrations().first(where: { $0.manifest.id == moduleID }),
                  item.manifest.apiVersion == Arc7zModuleAPI.version,
                  item.manifest.commands.contains(where: { $0.id == commandID }) else {
                throw ArchiveError(key: "modules.unknownCommand")
            }
            return item
        }
        let program = try executable(for: registration)
        let request = Arc7zModuleRequest(commandID: commandID, paths: files.map(\.path))
        return try workspace.withJob { folder in
            let input = folder.appendingPathComponent("input")
            let output = folder.appendingPathComponent("output")
            let diagnostics = folder.appendingPathComponent("diagnostics")
            try JSONEncoder().encode(request).write(to: input)
            try Data().write(to: output)
            try Data().write(to: diagnostics)
            let process = Process()
            process.executableURL = program
            process.currentDirectoryURL = registration.origin.deletingLastPathComponent()
            let inputHandle = try FileHandle(forReadingFrom: input)
            defer { try? inputHandle.close() }
            let outputHandle = try FileHandle(forWritingTo: output)
            defer { try? outputHandle.close() }
            let errorHandle = try FileHandle(forWritingTo: diagnostics)
            defer { try? errorHandle.close() }
            process.standardInput = inputHandle
            process.standardOutput = outputHandle
            process.standardError = errorHandle
            let exited = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in exited.signal() }
            try control.start(SubprocessDriver(process))
            defer { control.finish() }
            let deadline = ProcessInfo.processInfo.systemUptime + timeout
            do {
                while exited.wait(timeout: .now() + .milliseconds(25)) == .timedOut {
                    try control.check()
                    if ProcessInfo.processInfo.systemUptime >= deadline {
                        throw ArchiveError(key: "modules.timeout")
                    }
                    if try exceedsLimit(output, limit: responseLimit) || exceedsLimit(diagnostics, limit: responseLimit) {
                        throw ArchiveError(key: "modules.responseTooLarge")
                    }
                }
                try control.check()
            } catch {
                if process.isRunning {
                    _ = kill(process.processIdentifier, SIGKILL)
                    process.waitUntilExit()
                }
                throw error
            }
            if process.terminationStatus != 0 {
                let detail = (try? read(diagnostics, limit: responseLimit)).map { String(decoding: $0, as: UTF8.self) }
                throw ArchiveError(key: "modules.commandFailed",
                                   arguments: [String(process.terminationStatus)], detail: detail)
            }
            let data = try read(output, limit: responseLimit)
            do {
                return try JSONDecoder().decode(Arc7zModuleResponse.self, from: data)
            } catch {
                throw ArchiveError(key: "modules.invalidResponse")
            }
        }
    }

    /// Разрешает относительный путь к исполняемому файлу внутри каталога модуля.
    private func executable(for registration: Registration) throws -> URL {
        let name = registration.manifest.executable
        let folder = registration.origin.deletingLastPathComponent().standardizedFileURL
        let program = folder.appendingPathComponent(name).resolvingSymlinksInPath()
        guard !name.isEmpty, !name.hasPrefix("/"), program.path.hasPrefix(folder.path + "/"),
              (try? program.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
              FileManager.default.isExecutableFile(atPath: program.path) else {
            throw ArchiveError(key: "modules.invalidExecutable", detail: name)
        }
        return program
    }

    private static func validIdentifier(_ value: String) -> Bool {
        value.range(of: #"\A[A-Za-z0-9][A-Za-z0-9._-]{0,127}\z"#, options: .regularExpression) != nil
    }

    private func registrations() throws -> [Registration] {
        do {
            return try JSONDecoder().decode([Registration].self, from: Data(contentsOf: registry))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
    }

    private func save(_ items: [Registration]) throws -> [Arc7zModuleManifest] {
        try FileManager.default.createDirectory(at: registry.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(items).write(to: registry, options: .atomic)
        return items.map(\.manifest)
    }

    private func exceedsLimit(_ file: URL, limit: Int) throws -> Bool {
        let size = try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber
        return (size?.int64Value ?? 0) > Int64(limit)
    }

    private func read(_ file: URL, limit: Int) throws -> Data {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw ArchiveError(key: "modules.responseTooLarge") }
        return data
    }
}
