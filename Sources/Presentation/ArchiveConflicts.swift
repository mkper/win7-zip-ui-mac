import Arc7zDomain
import Foundation

final class ArchiveConflicts: @unchecked Sendable {
    private let condition = NSCondition()
    private var current: URL?
    private var decision: ConflictPolicy?
    private var remembered: ConflictPolicy?
    private var cancelled = false

    var pending: URL? {
        condition.withLock { current }
    }

    /// Регистрирует конфликт и приостанавливает рабочую операцию до решения в интерфейсе.
    func ask(_ url: URL, present: () -> Void) throws -> ConflictPolicy {
        condition.lock()
        if let remembered {
            condition.unlock()
            return remembered
        }
        current = url
        condition.unlock()
        present()
        condition.lock()
        defer {
            current = nil
            decision = nil
            condition.unlock()
        }
        while !cancelled, decision == nil { condition.wait() }
        guard !cancelled, let decision else { throw CancellationError() }
        return decision
    }

    /// Передаёт выбранное действие рабочей операции и при необходимости запоминает его для следующих конфликтов.
    func choose(_ policy: ConflictPolicy, applyToAll: Bool) {
        condition.withLock {
            guard current != nil else { return }
            decision = policy
            if applyToAll { remembered = policy }
            condition.broadcast()
        }
    }

    /// Отменяет ожидание и пробуждает рабочую операцию, если она ждёт решения.
    func cancel() {
        condition.withLock {
            cancelled = true
            condition.broadcast()
        }
    }
}
