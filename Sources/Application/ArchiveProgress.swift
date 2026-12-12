import Foundation

package final class ArchiveProgress: @unchecked Sendable {
    package enum Phase: String, Sendable {
        case preparing, compressing, extracting, savingArchive, savingFiles, cancelling, complete

    }

    package init() {}

    private let lock = NSLock()
    private var phase = Phase.preparing
    private var percent: Int?
    private var file: String?
    private var total: Double?
    private var startedAt: TimeInterval?
    private let operationStart = ProcessInfo.processInfo.systemUptime
    private var pausedAt: TimeInterval?
    private var pauseTime: TimeInterval = 0
    private var files: Int?

    /// Переключает этап операции и обновляет хронометраж и процент под блокировкой.
    package func begin(_ next: Phase, file: String? = nil) {
        lock.withLock {
            guard phase != .cancelling, phase != next else { return }
            phase = next
            self.file = file
            switch next {
            case .compressing, .extracting:
                percent = 0
                startedAt = ProcessInfo.processInfo.systemUptime
            case .savingArchive, .savingFiles:
                percent = max(percent ?? 0, 99)
                startedAt = nil
            case .complete:
                percent = 100
                startedAt = nil
            default:
                startedAt = nil
            }
        }
    }

    /// Сохраняет текущий путь, если операция ещё не отменена.
    package func setFile(_ path: String) {
        lock.withLock {
            if phase != .cancelling { file = path }
        }
    }

    /// Запоминает известный объём данных для расчёта скорости и обработанных байтов.
    package func setTotal(_ bytes: Double?) {
        lock.withLock { total = bytes }
    }

    /// Принимает новые проценты от движка и удерживает 100 процентов до завершения сохранения.
    package func setPercent(_ value: Int) {
        lock.withLock {
            guard phase == .compressing || phase == .extracting else { return }
            percent = max(percent ?? 0, min(value, 99))
        }
    }

    /// Увеличивает счётчик файлов по данным вывода движка.
    package func setFiles(_ value: Int) {
        lock.withLock { files = max(files ?? 0, value) }
    }

    /// Начинает или завершает паузу, исключая её время из расчётов скорости.
    package func setPaused(_ value: Bool) {
        lock.withLock {
            let now = ProcessInfo.processInfo.systemUptime
            if value && pausedAt == nil { pausedAt = now }
            if !value, let pausedAt {
                let interval = now - pausedAt
                pauseTime += interval
                startedAt = startedAt.map { $0 + interval }
                self.pausedAt = nil
            }
        }
    }

    /// Переводит прогресс в состояние отмены и прекращает расчёт времени.
    package func cancel() {
        lock.withLock {
            phase = .cancelling
            startedAt = nil
            pausedAt = nil
        }
    }

    package var snapshot: Snapshot {
        lock.withLock {
            var speed: Double?
            var remaining: Double?
            let now = pausedAt ?? ProcessInfo.processInfo.systemUptime
            if let startedAt, let percent, percent > 0 {
                let elapsed = now - startedAt
                if elapsed >= 0.2 {
                    let completed = Double(percent) / 100
                    speed = total.flatMap { $0 > 0 ? $0 * completed / elapsed : nil }
                    remaining = elapsed * (1 - completed) / completed
                }
            }
            return Snapshot(phase: phase, percent: percent, file: file, bytesPerSecond: speed, secondsRemaining: remaining,
                            elapsed: max(0, now - operationStart - pauseTime), paused: pausedAt != nil, total: total,
                            processed: percent.flatMap { value in total.map { $0 * Double(value) / 100 } }, files: files)
        }
    }
}
