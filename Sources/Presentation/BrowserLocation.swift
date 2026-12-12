import Foundation

enum BrowserLocation: Equatable, Sendable {
    case folder(URL)
    case archive(URL, String)

    /// Сравнивает путь, режим просмотра и внутренний путь архива для двух адресов панели.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.url.path == rhs.url.path && lhs.isArchive == rhs.isArchive && lhs.prefix == rhs.prefix
    }

    var url: URL {
        switch self {
        case .folder(let url), .archive(let url, _): url
        }
    }

    var prefix: String {
        if case .archive(_, let prefix) = self { return prefix }
        return ""
    }

    var isArchive: Bool {
        if case .archive = self { return true }
        return false
    }

    var editablePath: String {
        if case .archive(let url, let prefix) = self, !prefix.isEmpty {
            return "\(url.path)::/\(prefix)"
        }
        return url.path
    }

    var parent: BrowserLocation? {
        switch self {
        case .folder(let url):
            return url.path == "/" ? nil : .folder(url.deletingLastPathComponent())
        case .archive(let url, let prefix):
            guard !prefix.isEmpty else { return .folder(url.deletingLastPathComponent()) }
            return .archive(url, prefix.split(separator: "/").dropLast().joined(separator: "/"))
        }
    }
}
