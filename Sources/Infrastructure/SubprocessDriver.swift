import Arc7zApplication
import Darwin
import Foundation

/// Адаптирует системный процесс к операциям запуска, отмены и паузы.
struct SubprocessDriver: OperationDriver {
    let process: Process

    init(_ process: Process) { self.process = process }

    func start() throws { try process.run() }

    func cancel(wasPaused: Bool) {
        guard process.isRunning else { return }
        process.terminate()
        if wasPaused { _ = kill(process.processIdentifier, SIGCONT) }
    }

    func setPaused(_ paused: Bool) -> Bool {
        process.isRunning && kill(process.processIdentifier, paused ? SIGSTOP : SIGCONT) == 0
    }
}
