import AppKit

@MainActor
final class FinderServices: NSObject, NSApplicationDelegate {
    private weak var model: BrowserModel?
    private var pending: [(FinderArchiveAction, [URL])] = []

    /// Регистрирует делегат приложения как поставщика служб macOS.
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = self
    }

    /// Подключает модель окна и передаёт ей запросы, пришедшие во время запуска приложения.
    func attach(_ model: BrowserModel) {
        self.model = model
        let requests = pending
        pending.removeAll()
        for (action, files) in requests { model.useFinderService(action, files: files) }
    }

    /// Читает выбранные Finder файлы из буфера и передаёт их поддерживаемой службе.
    @objc func archiveService(_ board: NSPasteboard, userData: String?,
                              error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let userData, let action = FinderArchiveAction(rawValue: userData) else {
            error.pointee = "Неизвестная команда архиватора."
            return
        }
        let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else {
            error.pointee = "Выберите файлы в Finder."
            return
        }
        if let model {
            guard !model.busy, model.dialog == nil else {
                error.pointee = "Сначала завершите текущую операцию в архиваторе."
                return
            }
            model.useFinderService(action, files: urls)
        } else {
            pending.append((action, urls))
        }
        NSApp.activate()
        NSApp.windows.first(where: { $0.canBecomeKey })?.makeKeyAndOrderFront(nil)
    }
}
