import Foundation
import XCTest
@testable import RicePaperCore

final class WallpaperJournalTests: XCTestCase {
    private func record() -> WallpaperRecord {
        let options = WallpaperOptions(scaling: 3, clipping: true, fill: [0, 0, 0, 1])
        return WallpaperRecord(displayID: "stable-display-uuid",
            original: WallpaperState(url: URL(fileURLWithPath: "/original.jpg"), options: options),
            originalBookmark: Data([1, 2]),
            applied: WallpaperState(url: URL(fileURLWithPath: "/test.jpg"), options: options),
            appliedBookmark: Data([3, 4]))
    }

    func testRestorationOwnershipIncludesImageOptions() {
        let record = record()
        XCTAssertTrue(record.owns(record.applied))
        XCTAssertFalse(record.owns(record.original))
        var manual = record.applied
        manual.url = URL(fileURLWithPath: "/manual.jpg")
        XCTAssertFalse(record.owns(manual))
        manual = record.applied
        manual.options.clipping = false
        XCTAssertFalse(record.owns(manual))
    }

    func testJournalSurvivesRelaunchAndRecordRemoval() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WallpaperJournalStore(url: directory.appendingPathComponent("nested/journal.json"))
        XCTAssertEqual(try store.load(), WallpaperJournal())
        let journal = WallpaperJournal(records: [record()])
        try store.save(journal)
        let relaunched = WallpaperJournalStore(url: store.url)
        XCTAssertEqual(try relaunched.load(), journal)
        try relaunched.save(WallpaperJournal())
        XCTAssertEqual(try store.load().records, [])
    }

    func testCorruptAndFutureJournalsAreNotSilentlyReplaced() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WallpaperJournalStore(url: directory.appendingPathComponent("journal.json"))
        for bytes in [Data("broken JSON".utf8), try JSONEncoder().encode(WallpaperJournal(version: 99))] {
            try bytes.write(to: store.url)
            XCTAssertThrowsError(try store.load())
            XCTAssertEqual(try Data(contentsOf: store.url), bytes)
        }
    }

    func testFailedWriteRetainsPreviousJournal() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = WallpaperJournalStore(url: directory.appendingPathComponent("journal.json"))
        defer { try? FileManager.default.removeItem(at: directory) }
        let saved = WallpaperJournal(records: [record()])
        try store.save(saved)
        // An unencodable color component must fail before the atomic replacement.
        var invalid = saved
        invalid.records[0].original.options.fill = [.nan]
        XCTAssertThrowsError(try store.save(invalid))
        XCTAssertEqual(try store.load(), saved)
    }
}
