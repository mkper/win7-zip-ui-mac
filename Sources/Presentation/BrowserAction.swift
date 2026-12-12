import Arc7zLocalization

enum BrowserAction: String, CaseIterable, Identifiable {
    case add, extract, test, copy, move, delete, info

    var id: String { rawValue }
    var label: String {
        switch self {
        case .add: L10n.text("browser.add")
        case .extract: L10n.text("browser.extract")
        case .test: L10n.text("browser.test")
        case .copy: L10n.text("browser.copy")
        case .move: L10n.text("browser.move")
        case .delete: L10n.text("browser.delete")
        case .info: L10n.text("browser.info")
        }
    }
    var icon: String {
        switch self {
        case .add: "plus"
        case .extract: "arrow.down.to.line"
        case .test: "checkmark.shield"
        case .copy: "document.on.document"
        case .move: "arrow.right"
        case .delete: "trash"
        case .info: "info.circle"
        }
    }
    var shortcut: String {
        switch self {
        case .add: "⌘⇧A"
        case .extract: "⌘E"
        case .test: "⌘T"
        case .copy: "F5"
        case .move: "F6"
        case .delete: "⌘⌫"
        case .info: "⌘I"
        }
    }
}
