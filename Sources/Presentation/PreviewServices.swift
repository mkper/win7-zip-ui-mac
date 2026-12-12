#if DEBUG
import Arc7zApplication
import Arc7zDomain
import Arc7zPluginAPI
import Foundation

/// Возвращает данные превью через обычные порты приложения.
struct PreviewServices {}

extension PreviewServices: ArchiveOperations {
    func executable(for settings: ArchiveSettings) -> URL? { URL(fileURLWithPath: "/Example/7zz") }
    func read(_ url: URL, password: String?, headersEncrypted: Bool, control: OperationControl) throws -> ArchiveListing {
        PreviewFixtures.listing
    }
    func create(source: URL, names: [String], output: URL, options: ArchiveCreationOptions,
                password: String, control: OperationControl) throws -> URL { output }
    func add(source: URL, names: [String], listing: ArchiveListing, prefix: String,
             password: String?, mode: ArchiveUpdateMode, control: OperationControl) throws -> ArchiveListing { listing }
    func change(_ command: SevenZipCommand, listing: ArchiveListing, names: [String],
                password: String?, control: OperationControl) throws -> ArchiveListing { listing }
    func test(_ archive: URL, password: String?, control: OperationControl) throws {}
    func extract(_ listing: ArchiveListing, paths: [String], to destination: URL, policy: ConflictPolicy,
                 pathMode: ArchivePathMode, eliminateRoot: Bool, restoreLinks: Bool, password: String?,
                 control: OperationControl) throws -> Int { 1 }
    func materialize(_ listing: ArchiveListing, path: String, password: String?, control: OperationControl) throws -> URL {
        PreviewFixtures.file
    }
    func hash(source: URL, names: [String], method: HashMethod, control: OperationControl) throws -> String {
        "SHA256: 7a9e2517b8"
    }
    func benchmark(control: OperationControl) throws -> String { "7-Zip · 1200 MIPS" }
    func preview(_ archive: URL, path: String, password: String?, limit: Int,
                 control: OperationControl) throws -> ArchivePreview { PreviewFixtures.preview }
}

extension PreviewServices: LocalFiles {
    func entries(in folder: URL, flat: Bool, control: OperationControl) throws -> [LocalEntry] {
        PreviewFixtures.localEntries
    }
    func isDirectory(_ url: URL) -> Bool? {
        if url == PreviewFixtures.folder || url == PreviewFixtures.destination { return true }
        return PreviewFixtures.localEntries.first(where: { $0.url == url })?.isDirectory
    }
    func itemExists(_ url: URL) -> Bool { isDirectory(url) != nil }
    func canonicalURL(_ url: URL) -> URL { url.standardizedFileURL }
    func version(of url: URL) throws -> FileVersion { PreviewFixtures.version }
    func move(_ source: URL, to destination: URL) throws {}
    func createDirectory(_ url: URL) throws {}
    func createEmptyFile(_ url: URL) throws {}
    func trash(_ url: URL) throws {}
    func link(_ source: URL, to destination: URL, symbolic: Bool) throws {}
    func place(_ item: URL, in folder: URL, policy: ConflictPolicy, flatten: Bool,
               move: Bool, control: OperationControl) throws -> Int { 1 }
    func split(_ source: URL, into destination: URL, size: Int64, control: OperationControl) throws -> [URL] { [] }
    func join(_ first: URL, into destination: URL, control: OperationControl) throws -> URL { destination }
    func firstDifference(_ first: URL, _ second: URL, control: OperationControl) throws -> Int64? { nil }
    func writeChecksums(_ files: [URL], output: URL, control: OperationControl) throws {}
    func verifyChecksums(_ manifest: URL, control: OperationControl) throws -> [String] { [] }
    func comment(of file: URL) throws -> String { PreviewFixtures.text }
    func setComment(_ value: String, for file: URL) throws {}
}

extension PreviewServices: WorkspaceOperations, PreferenceStore {
    func createJob() throws -> URL { PreviewFixtures.destination }
    func discardJob(_ url: URL) {}
    func jobFolder(containing url: URL) -> URL? { nil }
    func clearOldJobs(excluding protected: Set<URL>, control: OperationControl) throws -> Int { 0 }
    func loadSettings() -> ArchiveSettings { ArchiveSettings() }
    func saveSettings(_ value: ArchiveSettings) throws {}
    func loadRecent() -> [URL] { [PreviewFixtures.archive] }
    func saveRecent(_ archives: [URL]) throws {}
}

extension PreviewServices: CommandConfiguration, ModuleRegistry {
    func profile(for command: SevenZipCommand) -> CommandProfile {
        CommandProfile(verb: command.rawValue, fixedOptions: [], allowedOptions: ["-bb0…3", "-bt"])
    }
    func options(for command: SevenZipCommand, settings: ArchiveSettings) throws -> [String] { [] }
    func installed() throws -> [Arc7zModuleManifest] { [] }
    func install(from manifest: URL) throws -> [Arc7zModuleManifest] { [] }
    func remove(id: String) throws -> [Arc7zModuleManifest] { [] }
    func run(moduleID: String, commandID: String, files: [URL], control: OperationControl) throws -> Arc7zModuleResponse {
        Arc7zModuleResponse(message: "Команда выполнена")
    }
}
#endif
