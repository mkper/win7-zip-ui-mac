import Foundation
import Arc7zApplication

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
