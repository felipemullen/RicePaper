import Foundation
import XCTest
@testable import RicePaperCore

final class StreamScheduleTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_000_000)

    func testDailyDefaultAndExactBoundary() {
        var schedule = StreamSchedule()
        schedule.reset(at: start)
        XCTAssertEqual(schedule.nextDue, start.addingTimeInterval(86400))
        XCTAssertFalse(schedule.isDue(at: start.addingTimeInterval(86399)))
        XCTAssertTrue(schedule.isDue(at: start.addingTimeInterval(86400)))
    }

    func testMissedIntervalsAdvanceOnceAndResetFromNow() {
        var schedule = StreamSchedule(count: 2, unit: .minutes)
        schedule.reset(at: start)
        let wake = start.addingTimeInterval(24 * 3600)
        XCTAssertTrue(schedule.isDue(at: wake))
        schedule.reset(at: wake)
        XCTAssertEqual(schedule.nextDue, wake.addingTimeInterval(120))
        XCTAssertFalse(schedule.isDue(at: wake))
    }

    func testManualNextOnlyResetsItsStream() {
        var words = StreamSchedule(unit: .minutes)
        var images = StreamSchedule(unit: .hours)
        words.reset(at: start)
        images.reset(at: start)
        let imageDue = images.nextDue
        words.reset(at: start.addingTimeInterval(30))
        XCTAssertEqual(words.nextDue, start.addingTimeInterval(90))
        XCTAssertEqual(images.nextDue, imageDue)
        let wordDue = words.nextDue
        images.reset(at: start.addingTimeInterval(40))
        XCTAssertEqual(words.nextDue, wordDue)
    }

    func testDisabledAndInvalidSchedules() {
        var schedule = StreamSchedule(enabled: false, count: 1, unit: .minutes)
        schedule.reset(at: start)
        XCTAssertNil(schedule.nextDue)
        XCTAssertFalse(schedule.isDue(at: start.addingTimeInterval(99999)))
        schedule.count = 0
        XCTAssertThrowsError(try schedule.validate())
        schedule.count = 1000
        XCTAssertThrowsError(try schedule.validate())
    }

    func testRetryGateDoesNotConsumeDueOrRetryEveryTick() {
        var schedule = StreamSchedule(unit: .minutes)
        schedule.reset(at: start)
        let now = start.addingTimeInterval(120)
        var gate = ScheduleRetryGate()
        XCTAssertTrue(gate.allows(at: now))
        gate.attempted(at: now)
        XCTAssertFalse(gate.allows(at: now.addingTimeInterval(5)))
        XCTAssertTrue(gate.allows(at: now.addingTimeInterval(60)))
        XCTAssertTrue(schedule.isDue(at: now))
        gate.clear()
        XCTAssertTrue(gate.allows(at: now))
    }

    func testSchedulesPersistWithProgressAndOlderStateRemainsCompatible() throws {
        var state = AppState()
        XCTAssertNil(state.wordSchedule)
        state.wordSchedule = StreamSchedule(count: 3, unit: .hours)
        state.wordSchedule?.reset(at: start)
        state.progress[state.selectedList] = "言う"
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AppStateStore(url: directory.appendingPathComponent("settings.json"))
        try store.save(state)
        XCTAssertEqual(try store.load(), state)
        var images = ImageFolderState()
        images.schedule = StreamSchedule(count: 2, unit: .days)
        images.schedule?.reset(at: start)
        let imageStore = ImageFolderStore(url: directory.appendingPathComponent("images.json"))
        try imageStore.save(images)
        XCTAssertEqual(try imageStore.load(), images)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        object.removeValue(forKey: "wordSchedule")
        let old = try JSONDecoder().decode(AppState.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.wordSchedule)
        XCTAssertEqual(old.progress, state.progress)
    }
}
