import Foundation

enum SevenZipCommand: String, CaseIterable, Identifiable, Sendable {
    case add = "a", list = "l", extract = "x", preview, test = "t", rename = "rn", delete = "d"
    case hash = "h", benchmark = "b"

    var id: String { rawValue }
    var verb: String { self == .preview ? "x" : rawValue }
    var fixedOptions: [String] {
        switch self {
        case .list: ["-slt"]
        case .preview: ["-so", "-bso2", "-bse2", "-bsp0"]
        default: []
        }
    }

    var title: String {
        switch self {
        case .add: "Создание и добавление"
        case .list: "Список содержимого"
        case .extract: "Извлечение"
        case .preview: "Просмотр файла"
        case .test: "Проверка целостности"
        case .rename: "Переименование"
        case .delete: "Удаление"
        case .hash: "Контрольные суммы"
        case .benchmark: "Тест производительности"
        }
    }

    var supportsThreads: Bool { self != .list }

    var allowedOptions: [String] {
        var options = ["-bb0…3", "-bt"]
        if supportsThreads { options.append("-mmt1…256") }
        if self == .add { options += ["-ssp", "-ssw"] }
        if self == .add || self == .rename || self == .delete { options.append("-stl") }
        return options
    }

    /// Распознаёт разрешённый аргумент для команды и возвращает группу взаимоисключающих параметров.
    func optionGroup(_ argument: String) -> String? {
        if ["-bb0", "-bb1", "-bb2", "-bb3"].contains(argument) { return "-bb" }
        if argument == "-bt" { return argument }
        if supportsThreads && argument.hasPrefix("-mmt"),
           let count = Int(argument.dropFirst(4)), (1...256).contains(count), argument == "-mmt\(count)" {
            return "-mmt"
        }
        if self == .add && ["-ssp", "-ssw"].contains(argument) { return argument }
        if argument == "-stl" && (self == .add || self == .rename || self == .delete) { return argument }
        return nil
    }
}

struct ArchiveSettings: Codable, Equatable, Sendable {
    var executablePath = ""
    var format: ArchiveFormat = .sevenZip
    var compression: Compression = .normal
    var solid = true
    var hideNames = true
    var conflicts: ConflictPolicy = .skip
    var threadCount = 0
    var commandOptions: [String: String] = [:]
    var browser: BrowserPreferences?
    var editorPath: String?

    static let storage = ArchiveEngine.temporaryRoot.appendingPathComponent("settings.json")

    /// Декодирует сохранённые настройки и использует значения по умолчанию при ошибке чтения.
    static func load() -> Self {
        guard let data = try? Data(contentsOf: storage),
              let settings = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return settings
    }

    /// Записывает настройки в JSON атомарной заменой файла.
    func save() throws {
        try FileManager.default.createDirectory(at: Self.storage.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: Self.storage, options: .atomic)
    }

    var customExecutable: String {
        (executablePath.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
    }

    var browserPreferences: BrowserPreferences { browser ?? BrowserPreferences() }

    /// Сохраняет текст пользовательских параметров или убирает пустое переопределение.
    mutating func setOptions(_ options: String, for command: SevenZipCommand) {
        commandOptions[command.rawValue] = options.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : options
    }

    /// Проверяет список параметров команды, отклоняет дубликаты и подставляет общую настройку потоков.
    func options(for command: SevenZipCommand) throws -> [String] {
        let arguments = (commandOptions[command.rawValue] ?? "").split(whereSeparator: \.isWhitespace).map(String.init)
        var groups = Set<String>()
        for argument in arguments {
            guard let group = command.optionGroup(argument) else {
                throw ArchiveError("Ключ «\(argument)» недоступен для команды \(command.verb).")
            }
            guard groups.insert(group).inserted else {
                throw ArchiveError("Для команды \(command.verb) ключ \(group) задан несколько раз.")
            }
        }
        if command.supportsThreads, (1...256).contains(threadCount), !groups.contains("-mmt") {
            return ["-mmt\(threadCount)"] + arguments
        }
        return arguments
    }
}
