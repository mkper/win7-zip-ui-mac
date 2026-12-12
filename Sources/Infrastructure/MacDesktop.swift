import AppKit
import Arc7zApplication
import UniformTypeIdentifiers

/// Подключает действия с Finder, редактором и ассоциациями macOS.
@MainActor
package struct MacDesktop: DesktopIntegration {
    private let bundle: URL

    package init(bundle: URL) { self.bundle = bundle }

    package func open(_ file: URL) {
        NSWorkspace.shared.open(file)
    }

    package func reveal(_ file: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }

    package func edit(_ file: URL, configuredEditor: String?) async throws {
        let path = configuredEditor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let editor = path.isEmpty ? NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit")
            : URL(fileURLWithPath: path)
        if let editor {
            _ = try await NSWorkspace.shared.open([file], withApplicationAt: editor, configuration: .init())
        } else {
            open(file)
        }
    }

    package func setDefaultHandler(for fileExtension: String) async throws {
        guard let type = UTType(filenameExtension: fileExtension) else { return }
        try await NSWorkspace.shared.setDefaultApplication(at: bundle, toOpen: type)
    }
}
