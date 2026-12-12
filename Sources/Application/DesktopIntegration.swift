import Foundation

@MainActor
package protocol DesktopIntegration: Sendable {
    func open(_ file: URL)
    func reveal(_ file: URL)
    func edit(_ file: URL, configuredEditor: String?) async throws
    func setDefaultHandler(for fileExtension: String) async throws
}
