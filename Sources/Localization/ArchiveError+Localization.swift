import Arc7zDomain
import Foundation

extension ArchiveError: LocalizedError {
    public var errorDescription: String? {
        guard let localizationKey else { return message }
        return L10n.Catalog().text(localizationKey, arguments: arguments)
    }
}
