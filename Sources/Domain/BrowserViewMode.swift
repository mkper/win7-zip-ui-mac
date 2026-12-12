import Foundation

package enum BrowserViewMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case details, list, smallIcons, largeIcons

    package var id: String { rawValue }

    /// Читает стабильный идентификатор или прежнее русское значение из сохранённых настроек.
    package init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        let legacy: [String: Self] = [
            "Таблица": .details, "Список": .list, "Мелкие значки": .smallIcons, "Крупные значки": .largeIcons
        ]
        guard let mode = Self(rawValue: value) ?? legacy[value] else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown view mode")
        }
        self = mode
    }
}
