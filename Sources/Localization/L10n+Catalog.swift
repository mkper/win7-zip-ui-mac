import Foundation

extension L10n {
    struct Catalog {
        private let selected: Bundle
        private let fallback: Bundle
        private let locale: Locale

        /// Выбирает ресурсы языка macOS или явно указанного языка и задаёт резервный русский каталог.
        init(language: String? = nil, locale: Locale = .current) {
            let main = Bundle.main
            #if SWIFT_PACKAGE
            // Установленное приложение содержит переводы в своих ресурсах. Canvas загружает пакет ресурсов SwiftPM.
            let hasMainCatalog = main.url(forResource: "Localizable", withExtension: "strings",
                                          subdirectory: nil, localization: "ru") != nil
            let resources = hasMainCatalog ? main : Bundle.module
            #else
            let resources = main
            #endif
            let russian = resources.url(forResource: "ru", withExtension: "lproj").flatMap(Bundle.init(url:))
            let requested = (language ?? resources.preferredLocalizations.first).flatMap {
                resources.url(forResource: $0, withExtension: "lproj").flatMap(Bundle.init(url:))
            }
            fallback = russian ?? resources
            selected = requested ?? fallback
            self.locale = locale
        }

        /// Находит перевод и форматирует значения с учётом пользовательского региона.
        func text(_ key: String, arguments: [any CustomStringConvertible] = []) -> String {
            let defaultText = fallback.localizedString(forKey: key, value: nil, table: nil)
            let format = selected.localizedString(forKey: key, value: defaultText, table: nil)
            guard !arguments.isEmpty else { return format }
            let values: [any CVarArg] = arguments.map { argument in
                if let count = argument as? Int {
                    return count.formatted(.number.locale(locale))
                }
                return argument.description
            }
            return String(format: format, locale: locale, arguments: values)
        }
    }
}
