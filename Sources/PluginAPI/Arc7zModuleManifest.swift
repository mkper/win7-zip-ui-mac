import Foundation

/// Описывает модуль и исполняемый файл относительно каталога манифеста.
public struct Arc7zModuleManifest: Codable, Identifiable, Sendable, Equatable {
    public let apiVersion: Int
    public let id: String
    public let title: String
    public let executable: String
    public let commands: [Arc7zModuleCommand]

    public init(apiVersion: Int = Arc7zModuleAPI.version, id: String, title: String,
                executable: String, commands: [Arc7zModuleCommand]) {
        self.apiVersion = apiVersion
        self.id = id
        self.title = title
        self.executable = executable
        self.commands = commands
    }
}
