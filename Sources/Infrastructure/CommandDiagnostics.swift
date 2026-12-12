import Foundation

final class CommandDiagnostics: @unchecked Sendable {
    private let completed = DispatchGroup()
    private var tail = Data()

    /// Запускает чтение диагностического потока параллельно с чтением основных данных.
    init(_ handle: FileHandle) {
        completed.enter()
        DispatchQueue.global(qos: .utility).async {
            defer { self.completed.leave() }
            while let chunk = try? handle.read(upToCount: 4096), !chunk.isEmpty {
                self.tail.append(chunk)
                if self.tail.count > 16_384 { self.tail.removeFirst(self.tail.count - 16_384) }
            }
        }
    }

    /// Дожидается окончания чтения и возвращает накопленную диагностику.
    func result() -> Data {
        completed.wait()
        return tail
    }
}
