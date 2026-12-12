import Foundation

/// JSON-запрос, доступный процессу расширения в стандартном вводе.
public struct Arc7zModuleRequest: Codable, Sendable, Equatable {
    public let apiVersion: Int
    public let commandID: String
    public let paths: [String]

    public init(apiVersion: Int = Arc7zModuleAPI.version, commandID: String, paths: [String]) {
        self.apiVersion = apiVersion
        self.commandID = commandID
        self.paths = paths
    }
}
