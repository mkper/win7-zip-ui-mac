import Arc7zDomain
import Foundation

package protocol ArchiveOperations: Sendable {
    func executable(for settings: ArchiveSettings) -> URL?
    func read(_ url: URL, password: String?, headersEncrypted: Bool, control: OperationControl) throws -> ArchiveListing
    func create(source: URL, names: [String], output: URL, options: ArchiveCreationOptions,
                password: String, control: OperationControl) throws -> URL
    func add(source: URL, names: [String], listing: ArchiveListing, prefix: String,
             password: String?, mode: ArchiveUpdateMode, control: OperationControl) throws -> ArchiveListing
    func change(_ command: SevenZipCommand, listing: ArchiveListing, names: [String],
                password: String?, control: OperationControl) throws -> ArchiveListing
    func test(_ archive: URL, password: String?, control: OperationControl) throws
    func extract(_ listing: ArchiveListing, paths: [String], to destination: URL, policy: ConflictPolicy,
                 pathMode: ArchivePathMode, eliminateRoot: Bool, restoreLinks: Bool, password: String?,
                 control: OperationControl) throws -> Int
    func materialize(_ listing: ArchiveListing, path: String, password: String?, control: OperationControl) throws -> URL
    func hash(source: URL, names: [String], method: HashMethod, control: OperationControl) throws -> String
    func benchmark(control: OperationControl) throws -> String
    func preview(_ archive: URL, path: String, password: String?, limit: Int, control: OperationControl) throws -> ArchivePreview
}
