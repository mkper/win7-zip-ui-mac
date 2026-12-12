import Arc7zDomain
import Foundation

package final class OperationControl: @unchecked Sendable {
    package let settings: ArchiveSettings
    package let progress: ArchiveProgress?
    private let resolveConflict: (@Sendable (URL) throws -> ConflictPolicy)?
    private let lock = NSLock()
    private var driver: (any OperationDriver)?
    private var cancelled = false
    private var paused = false

    package init(settings: ArchiveSettings = ArchiveSettings(), progress: ArchiveProgress? = nil,
                 resolveConflict: (@Sendable (URL) throws -> ConflictPolicy)? = nil) {
        self.settings = settings
        self.progress = progress
        self.resolveConflict = resolveConflict
    }

    /// Регистрирует драйвер и запускает работу, только если запрос ещё активен.
    package func start(_ driver: any OperationDriver) throws {
        try lock.withLock {
            guard !cancelled else { throw CancellationError() }
            try driver.start()
            self.driver = driver
        }
    }

    /// Освобождает драйвер после завершения работы.
    package func finish() {
        lock.withLock {
            driver = nil
            paused = false
        }
    }

    /// Помечает операцию отменённой и передаёт отмену текущему драйверу.
    package func cancel() {
        progress?.cancel()
        lock.withLock {
            guard !cancelled else { return }
            cancelled = true
            driver?.cancel(wasPaused: paused)
        }
    }

    /// Переключает паузу при подтверждении от драйвера.
    package func togglePause() {
        lock.withLock {
            guard !cancelled, driver?.setPaused(!paused) == true else { return }
            paused.toggle()
            progress?.setPaused(paused)
        }
    }

    /// Проверяет отмену между шагами операции.
    package func check() throws {
        try lock.withLock {
            if cancelled { throw CancellationError() }
        }
    }

    /// Запрашивает решение для конфликтующего пути назначения.
    package func conflict(at url: URL) throws -> ConflictPolicy {
        try check()
        guard let resolveConflict else {
            throw ArchiveError(key: "engine.chooseWhatToDoWhenNamesConflict", detail: url.path)
        }
        return try resolveConflict(url)
    }
}
