#if DEBUG
import Arc7zApplication
import Foundation

/// Подставной рабочий стол для действий в холсте Xcode.
struct PreviewDesktop: DesktopIntegration {
    func open(_ file: URL) {}
    func reveal(_ file: URL) {}
    func edit(_ file: URL, configuredEditor: String?) async throws {}
    func setDefaultHandler(for fileExtension: String) async throws {}
}
#endif
