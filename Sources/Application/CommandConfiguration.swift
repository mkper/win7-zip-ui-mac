import Arc7zDomain

package protocol CommandConfiguration: Sendable {
    func profile(for command: SevenZipCommand) -> CommandProfile
    func options(for command: SevenZipCommand, settings: ArchiveSettings) throws -> [String]
}
