import Arc7zApplication

final class RecordingDriver: OperationDriver, @unchecked Sendable {
    private(set) var events: [String] = []

    func start() throws { events.append("start") }
    func setPaused(_ paused: Bool) -> Bool {
        events.append(paused ? "pause" : "resume")
        return true
    }
    func cancel(wasPaused: Bool) { events.append(wasPaused ? "cancel:paused" : "cancel:running") }
}
