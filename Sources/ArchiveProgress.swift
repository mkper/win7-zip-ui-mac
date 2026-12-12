import Foundation

final class ArchiveProgress: @unchecked Sendable {
    enum Phase: String, Sendable {
        case preparing = "Подготовка файлов…"
        case compressing = "Сжатие…"
        case extracting = "Распаковка…"
        case savingArchive = "Сохранение архива…"
        case savingFiles = "Перенос файлов в папку назначения…"
        case cancelling = "Отмена…"
        case complete = "Завершено"
    }

    struct Snapshot: Sendable {
        let phase: Phase
        let percent: Int?
        let file: String?
        let bytesPerSecond: Double?
        let secondsRemaining: Double?
        let elapsed: TimeInterval
        let paused: Bool
        let total: Double?
        let processed: Double?
        let files: Int?
    }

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
    func begin(_ next: Phase, file: String? = nil) {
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
    func setFile(_ path: String) {
        lock.withLock {
            if phase != .cancelling { file = path }
        }
    }

    /// Запоминает известный объём данных для расчёта скорости и обработанных байтов.
    func setTotal(_ bytes: Double?) {
        lock.withLock { total = bytes }
    }

    /// Принимает новые проценты от движка и удерживает 100 процентов до завершения сохранения.
    func setPercent(_ value: Int) {
        lock.withLock {
            guard phase == .compressing || phase == .extracting else { return }
            percent = max(percent ?? 0, min(value, 99))
        }
    }

    /// Увеличивает счётчик файлов по данным вывода движка.
    func setFiles(_ value: Int) {
        lock.withLock { files = max(files ?? 0, value) }
    }

    /// Начинает или завершает паузу, исключая её время из расчётов скорости.
    func setPaused(_ value: Bool) {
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
    func cancel() {
        lock.withLock {
            phase = .cancelling
            startedAt = nil
            pausedAt = nil
        }
    }

    var snapshot: Snapshot {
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

struct SevenZipProgressReader {
    let progress: ArchiveProgress
    let phase: ArchiveProgress.Phase
    private var line = Data()
    private var log = Data()

    /// Настраивает чтение вывода 7‑Zip для этапа сжатия или распаковки.
    init(progress: ArchiveProgress, phase: ArchiveProgress.Phase) {
        self.progress = progress
        self.phase = phase
    }

    /// Накапливает очередную порцию вывода и выделяет обновления консольной строки.
    mutating func consume(_ chunk: Data) {
        // 7-Zip clears its previous console update with backspaces on macOS.
        for byte in chunk {
            switch byte {
            case 8, 10, 13:
                flushLine()
            default:
                if line.count < 64 * 1024 { line.append(byte) }
            }
        }
    }

    /// Обрабатывает незавершённую строку и возвращает остаток диагностического журнала.
    mutating func finish() -> Data {
        flushLine()
        return log
    }

    /// Обновляет показатели по распознанной строке или добавляет её в ограниченный журнал.
    private mutating func flushLine() {
        guard !line.isEmpty else { return }
        let text = String(decoding: line, as: UTF8.self).trimmingCharacters(in: .whitespaces)
        line.removeAll(keepingCapacity: true)
        guard !text.isEmpty else { return }

        if let mark = text.firstIndex(of: "%"), let percent = Int(text[..<mark]), (0...100).contains(percent) {
            progress.begin(phase)
            progress.setPercent(percent)
            let tail = text[text.index(after: mark)...]
            if let count = tail.split(separator: " ").first.flatMap({ Int($0) }) { progress.setFiles(count) }
            if let separator = tail.range(of: phase == .compressing ? " + " : " - ") {
                progress.setFile(String(tail[separator.upperBound...]))
            }
            return
        }

        if text.hasPrefix("Creating archive:") || text.hasPrefix("Updating archive:") || text.hasPrefix("Extracting archive:") {
            progress.begin(phase)
        }
        if text.hasPrefix("Add new data to archive:"),
           let suffix = text.range(of: " bytes"),
           let quantity = text[..<suffix.lowerBound].split(separator: " ").last,
           let total = Double(quantity) {
            progress.setTotal(total)
        }
        if text.hasPrefix(phase == .compressing ? "+ " : "- ") {
            progress.begin(phase)
            progress.setFile(String(text.dropFirst(2)))
        }

        log.append(contentsOf: text.utf8)
        log.append(10)
        if log.count > 32 * 1024 { log.removeFirst(log.count - 32 * 1024) }
    }
}
