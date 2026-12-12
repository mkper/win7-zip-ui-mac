import Arc7zDomain
import Foundation

package protocol PreferenceStore: Sendable {
    func loadSettings() -> ArchiveSettings
    func saveSettings(_ value: ArchiveSettings) throws
    func loadRecent() -> [URL]
    func saveRecent(_ archives: [URL]) throws
}
