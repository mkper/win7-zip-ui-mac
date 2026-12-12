package enum L10n {
    private static let catalog = Catalog()

    /// Возвращает текст текущего языка приложения и подставляет аргументы по позициям.
    package static func text(_ key: String, _ arguments: any CustomStringConvertible...) -> String {
        catalog.text(key, arguments: arguments)
    }
}
