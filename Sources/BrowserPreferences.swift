import Foundation

enum BrowserViewMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case details = "Таблица", list = "Список", smallIcons = "Мелкие значки", largeIcons = "Крупные значки"
    var id: String { rawValue }
}

struct BrowserPreferences: Codable, Equatable, Sendable {
    var viewMode = BrowserViewMode.details
    var autoRefresh = false
    var toolbar = true
    var toolbarLabels = true
    var largeButtons = false
    var favorites: [String] = []
    var folderHistory: [String] = []

    /// Добавляет посещённую папку в начало ограниченной истории и убирает дубликат.
    mutating func rememberFolder(_ path: String) {
        folderHistory.removeAll { $0 == path }
        folderHistory.insert(path, at: 0)
        if folderHistory.count > 32 { folderHistory.removeLast(folderHistory.count - 32) }
    }
}

enum FileMask {
    /// Преобразует маску с подстановочными символами в регулярное выражение для имени файла.
    static func expression(_ mask: String) throws -> NSRegularExpression {
        let pieces = mask.map { character -> String in
            switch character {
            case "*": ".*"
            case "?": "."
            default: NSRegularExpression.escapedPattern(for: String(character))
            }
        }
        return try NSRegularExpression(pattern: "\\A" + pieces.joined() + "\\z",
                                       options: [.caseInsensitive, .dotMatchesLineSeparators])
    }
}
