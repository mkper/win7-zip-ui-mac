import Arc7zApplication
import Foundation
import XCTest

final class OperationControlTests: XCTestCase {
    /// Проверяет запуск, паузу и отмену через внедрённый драйвер вместо системного процесса.
    func testOperationUsesInjectedDriver() throws {
        let driver = RecordingDriver()
        let control = OperationControl()
        try control.start(driver)
        control.togglePause()
        control.cancel()
        XCTAssertEqual(driver.events, ["start", "pause", "cancel:paused"])
        XCTAssertThrowsError(try control.check())
        XCTAssertThrowsError(try control.start(driver))
    }
}
