import Foundation

package struct BrowserPreferences: Codable, Equatable, Sendable {
    package var viewMode = BrowserViewMode.details
    package var autoRefresh = false
    package var toolbar = true
    package var toolbarLabels = true
    package var largeButtons = false
    package var favorites: [String] = []
    package var folderHistory: [String] = []

    package init() {}

    /// Добавляет посещённую папку в начало ограниченной истории и убирает дубликат.
    package mutating func rememberFolder(_ path: String) {
        folderHistory.removeAll { $0 == path }
        folderHistory.insert(path, at: 0)
        if folderHistory.count > 32 { folderHistory.removeLast(folderHistory.count - 32) }
    }
}
