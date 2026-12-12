import Arc7zDomain
import Foundation

package protocol LocalFiles: Sendable {
    func entries(in folder: URL, flat: Bool, control: OperationControl) throws -> [LocalEntry]
    func isDirectory(_ url: URL) -> Bool?
    func itemExists(_ url: URL) -> Bool
    func canonicalURL(_ url: URL) -> URL
    func version(of url: URL) throws -> FileVersion
    func move(_ source: URL, to destination: URL) throws
    func createDirectory(_ url: URL) throws
    func createEmptyFile(_ url: URL) throws
    func trash(_ url: URL) throws
    func link(_ source: URL, to destination: URL, symbolic: Bool) throws
    func place(_ item: URL, in folder: URL, policy: ConflictPolicy, flatten: Bool, move: Bool,
               control: OperationControl) throws -> Int
    func split(_ source: URL, into destination: URL, size: Int64, control: OperationControl) throws -> [URL]
    func join(_ first: URL, into destination: URL, control: OperationControl) throws -> URL
    func firstDifference(_ first: URL, _ second: URL, control: OperationControl) throws -> Int64?
    func writeChecksums(_ files: [URL], output: URL, control: OperationControl) throws
    func verifyChecksums(_ manifest: URL, control: OperationControl) throws -> [String]
    func comment(of file: URL) throws -> String
    func setComment(_ value: String, for file: URL) throws
}
