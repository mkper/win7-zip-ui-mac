import Arc7zPluginAPI
import Foundation

extension ExecutableModules {
    struct Registration: Codable {
        let manifest: Arc7zModuleManifest
        let origin: URL
    }
}
