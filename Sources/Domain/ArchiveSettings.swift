import Foundation

package struct ArchiveSettings: Codable, Equatable, Sendable {
    package var executablePath = ""
    package var format: ArchiveFormat = .sevenZip
    package var compression: Compression = .normal
    package var solid = true
    package var hideNames = true
    package var conflicts: ConflictPolicy = .skip
    package var threadCount = 0
    package var commandOptions: [String: String] = [:]
    package var browser: BrowserPreferences?
    package var editorPath: String?

    package var browserPreferences: BrowserPreferences { browser ?? BrowserPreferences() }

    /// Сохраняет текст пользовательских параметров или убирает пустое переопределение.
    package mutating func setOptions(_ options: String, for command: SevenZipCommand) {
        commandOptions[command.rawValue] = options.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : options
    }

    /// Создаёт настройки с прежними значениями по умолчанию.
    package init(executablePath: String = "", format: ArchiveFormat = .sevenZip, compression: Compression = .normal,
                 solid: Bool = true, hideNames: Bool = true, conflicts: ConflictPolicy = .skip, threadCount: Int = 0,
                 commandOptions: [String: String] = [:], browser: BrowserPreferences? = nil, editorPath: String? = nil) {
        self.executablePath = executablePath
        self.format = format
        self.compression = compression
        self.solid = solid
        self.hideNames = hideNames
        self.conflicts = conflicts
        self.threadCount = threadCount
        self.commandOptions = commandOptions
        self.browser = browser
        self.editorPath = editorPath
    }
}
