/// Управление работой адаптера без зависимости от Foundation.Process и системных сигналов.
package protocol OperationDriver: Sendable {
    func start() throws
    func cancel(wasPaused: Bool)
    func setPaused(_ paused: Bool) -> Bool
}
