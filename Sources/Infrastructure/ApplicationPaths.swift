import Foundation

/// Расположение файлов сборки, установленных настроек и начальной панели.
package struct ApplicationPaths {
    package let initialFolder: URL
    package let home: URL
    package let dataFolder: URL

    package init(bundle: Bundle = .main, manager: FileManager = .default) {
        let directory = URL(filePath: manager.currentDirectoryPath, directoryHint: .isDirectory)
        let project = Self.projectFolder(for: bundle.bundleURL, workingDirectory: directory)
        home = manager.homeDirectoryForCurrentUser
        initialFolder = project ?? home
        dataFolder = Self.workFolder(for: project, applicationSupport: home
            .appendingPathComponent("Library/Application Support", isDirectory: true))
    }

    /// Определяет корень рабочей копии по расположению пакета или рабочему каталогу тестов.
    package static func projectFolder(for bundle: URL, workingDirectory: URL) -> URL? {
        guard bundle.pathExtension == "app" else { return workingDirectory }
        let folder = bundle.deletingLastPathComponent()
        let bin = folder.deletingLastPathComponent()
        let out = bin.deletingLastPathComponent()
        if folder.lastPathComponent.hasPrefix("macos-"), bin.lastPathComponent == "bin", out.lastPathComponent == "out" {
            return out.deletingLastPathComponent()
        }
        let projectFiles = ["build.sh", "Package.swift"]
        return projectFiles.allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) } ? folder : nil
    }

    /// Возвращает каталог данных проекта или установленного приложения.
    package static func workFolder(for project: URL?, applicationSupport: URL) -> URL {
        project?.appendingPathComponent(".tmp/archive-work", isDirectory: true)
            ?? applicationSupport.appendingPathComponent("local.arc7z.filemanager", isDirectory: true)
    }
}
