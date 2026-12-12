import Arc7zPresentation
import Arc7zInfrastructure
import Arc7zApplication
import Arc7zLocalization
import AppKit
import SwiftUI

@main
struct Arc7zApp: App {
    @StateObject private var model: BrowserModel
    @NSApplicationDelegateAdaptor(FinderServices.self) private var services

    init() {
        let paths = ApplicationPaths()
        let workspace = DiskWorkspace(root: paths.dataFolder)
        let files = FileUtilities(workspace: workspace)
        let commands = SevenZipConfiguration()
        let archive = ArchiveEngine(workspace: workspace, files: files, configuration: commands)
        let dependencies = BrowserDependencies(
            workflow: ArchiveWorkflow(archives: archive, workspace: workspace, files: files),
            fileWorkflow: FileWorkflow(archives: archive, files: files),
            preferences: PreferenceFiles(root: paths.dataFolder), commands: commands,
            desktop: MacDesktop(bundle: Bundle.main.bundleURL),
            modules: ExecutableModules(root: paths.dataFolder, workspace: workspace),
            initialFolder: paths.initialFolder, home: paths.home
        )
        _model = StateObject(wrappedValue: BrowserModel(dependencies: dependencies))
    }

    var body: some Scene {
        Window(L10n.text("app.name"), id: "browser") {
            BrowserView(model: model)
                .onAppear { services.attach(model) }
        }
        .defaultSize(width: 1090, height: 660)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands { BrowserCommands(model: model) }

        Settings {
            ArchiveSettingsView(model: model)
        }
    }
}
