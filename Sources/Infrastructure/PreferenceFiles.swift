import Arc7zApplication
import Arc7zDomain
import Foundation

/// Хранит настройки и историю в существующем формате JSON.
package struct PreferenceFiles: PreferenceStore {
    private let root: URL

    package init(root: URL) { self.root = root }

    package func loadSettings() -> ArchiveSettings {
        read(ArchiveSettings.self, name: "settings.json") ?? ArchiveSettings()
    }

    package func saveSettings(_ value: ArchiveSettings) throws {
        try write(value, name: "settings.json")
    }

    package func loadRecent() -> [URL] {
        (read([String].self, name: "recent.json") ?? []).map { URL(fileURLWithPath: $0) }
    }

    package func saveRecent(_ archives: [URL]) throws {
        try write(archives.map(\.path), name: "recent.json")
    }

    private func read<T: Decodable>(_ type: T.Type, name: String) -> T? {
        guard let data = try? Data(contentsOf: root.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func write<T: Encodable>(_ value: T, name: String) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: root.appendingPathComponent(name), options: .atomic)
    }
}
