import Foundation

/// Команда, которую приложение добавляет в меню инструментов.
public struct Arc7zModuleCommand: Codable, Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}
