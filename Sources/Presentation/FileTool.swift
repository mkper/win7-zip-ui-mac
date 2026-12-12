import Arc7zLocalization

enum FileTool: String, CaseIterable, Identifiable {
    case split, join, hash, makeChecksum, verifyChecksum, compare, comment, symbolicLink, hardLink

    var title: String {
        switch self {
        case .split: L10n.text("browser.splitFile")
        case .join: L10n.text("browser.joinParts")
        case .hash: L10n.text("browser.calculateChecksums")
        case .makeChecksum: L10n.text("browser.createShaFile")
        case .verifyChecksum: L10n.text("browser.verifyShaFile")
        case .compare: L10n.text("browser.compareTwoFiles")
        case .comment: L10n.text("browser.finderComment")
        case .symbolicLink: L10n.text("browser.createSymbolicLink")
        case .hardLink: L10n.text("browser.createHardLink")
        }
    }
    var id: String { rawValue }
}
