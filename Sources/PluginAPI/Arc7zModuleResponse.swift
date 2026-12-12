import Foundation

/// JSON-ответ модуля со строкой для показа пользователю.
public struct Arc7zModuleResponse: Codable, Sendable, Equatable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}
