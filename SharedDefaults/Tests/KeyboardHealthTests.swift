import XCTest
@testable import SharedDefaults

final class KeyboardHealthTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000)

    func testAProcessThatClosedItsKeyboardBeforeItEndedIsNotCountedAsEndedWhileShown() {
        var health = KeyboardHealth(since: start)
        health.processStarted(at: start)
        health.opened(startSeconds: 0.7)
        health.closed()
        health.processStarted(at: start.addingTimeInterval(60))
        XCTAssertEqual(health.processStarts, 2)
        XCTAssertEqual(health.endedWhileShown, 0)
        XCTAssertNil(health.lastEndedWhileShown)
    }

    func testAProcessThatEndedUnderItsKeyboardIsCountedOnceByTheNextProcess() {
        var health = KeyboardHealth(since: start)
        health.processStarted(at: start)
        health.opened(startSeconds: 0.7)
        let nextStart = start.addingTimeInterval(60)
        health.processStarted(at: nextStart)
        XCTAssertEqual(health.endedWhileShown, 1)
        XCTAssertEqual(health.lastEndedWhileShown, nextStart)
        XCTAssertFalse(health.isShowing)
        health.processStarted(at: nextStart.addingTimeInterval(60))
        XCTAssertEqual(health.endedWhileShown, 1)
    }

    func testTheSlowestStartAndTheExtremesOfMemoryAreKept() {
        var health = KeyboardHealth(since: start)
        health.opened(startSeconds: 0.7)
        health.opened(startSeconds: nil)
        health.opened(startSeconds: 3.2)
        health.opened(startSeconds: 0.5)
        XCTAssertEqual(health.openings, 4)
        XCTAssertEqual(health.slowestStartSeconds, 3.2)
        health.measured(footprintMegabytes: 20, availableMegabytes: nil)
        XCTAssertNil(health.leastAvailableMegabytes)
        health.measured(footprintMegabytes: 41, availableMegabytes: 36)
        health.measured(footprintMegabytes: 30, availableMegabytes: 47)
        XCTAssertEqual(health.peakFootprintMegabytes, 41)
        XCTAssertEqual(health.leastAvailableMegabytes, 36)
    }

    func testARecordIsReadBackAsStoredAndAnUnreadableOneAsNone() {
        let suiteName = "dev.fperson.hayatar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        XCTAssertNil(KeyboardHealth.stored(in: defaults))
        var health = KeyboardHealth(since: start)
        health.processStarted(at: start)
        health.opened(startSeconds: 0.7)
        health.memoryWarned()
        health.store(in: defaults)
        XCTAssertEqual(KeyboardHealth.stored(in: defaults), health)
        defaults.set(Data("not a record".utf8), forKey: "keyboardHealth")
        XCTAssertNil(KeyboardHealth.stored(in: defaults))
    }
}
