import Arc7zPluginAPI
import Foundation

package protocol ModuleRegistry: Sendable {
    func installed() throws -> [Arc7zModuleManifest]
    func install(from manifest: URL) throws -> [Arc7zModuleManifest]
    func remove(id: String) throws -> [Arc7zModuleManifest]
    func run(moduleID: String, commandID: String, files: [URL], control: OperationControl) throws -> Arc7zModuleResponse
}
