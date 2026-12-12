import Foundation

package struct ArchiveError: Error {
    package let message: String
    package let detail: String?
    package let passwordRequired: Bool

    /// Сохраняет пользовательское сообщение, подробности и признак необходимости пароля.
    package init(_ message: String, detail: String? = nil, passwordRequired: Bool = false) {
        self.message = message
        self.detail = detail
        self.passwordRequired = passwordRequired
        self.localizationKey = nil
        self.arguments = []
    }

    package let localizationKey: String?
    package let arguments: [String]

    /// Сохраняет ключ и аргументы ошибки для локализации на границе приложения.
    package init(key: String, arguments: [String] = [], detail: String? = nil) {
        self.message = key
        self.detail = detail
        self.passwordRequired = false
        self.localizationKey = key
        self.arguments = arguments
    }
}
