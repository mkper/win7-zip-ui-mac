import Arc7zApplication
import Foundation

/// Зависимости окна, предоставленные точкой композиции.
package struct BrowserDependencies: Sendable {
    let workflow: ArchiveWorkflow
    let fileWorkflow: FileWorkflow
    let preferences: any PreferenceStore
    let commands: any CommandConfiguration
    let desktop: any DesktopIntegration
    let modules: any ModuleRegistry
    let initialFolder: URL
    let home: URL

    var archives: any ArchiveOperations { workflow.archives }
    var files: any LocalFiles { workflow.files }
    var workspace: any WorkspaceOperations { workflow.workspace }

    package init(workflow: ArchiveWorkflow, fileWorkflow: FileWorkflow,
                 preferences: any PreferenceStore, commands: any CommandConfiguration,
                 desktop: any DesktopIntegration, modules: any ModuleRegistry, initialFolder: URL, home: URL) {
        self.workflow = workflow
        self.fileWorkflow = fileWorkflow
        self.preferences = preferences
        self.commands = commands
        self.desktop = desktop
        self.modules = modules
        self.initialFolder = initialFolder
        self.home = home
    }
}
