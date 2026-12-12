import Foundation
import XCTest
@testable import RicePaperCore

final class OfflineDictionaryTests: XCTestCase {
    func testReadingAndSenseRestrictionsAndRawInput() {
        let entry = JMdictEntry(id: 1,
            writings: [.init(text: "甲"), .init(text: "乙")],
            readings: [.init(text: "こう", restrictions: ["甲"]), .init(text: "おつ", restrictions: ["乙"])],
            senses: [.init(readings: ["こう"], writings: ["甲"], glosses: ["first"]),
                     .init(readings: ["おつ"], writings: ["乙"], glosses: ["second"])])
        XCTAssertEqual(entry.match("甲")?.definition, "first")
        XCTAssertEqual(entry.match("乙")?.reading, "おつ")
        XCTAssertEqual(entry.match("こう")?.word, "こう")
        XCTAssertEqual(entry.match("こう")?.definition, "first")
        XCTAssertNil(entry.match("unmatched"))
    }

    func testNoKanjiReadingNeverAppliesWrittenSense() {
        let entry = JMdictEntry(id: 1, writings: [.init(text: "字")],
            readings: [.init(text: "かな", noKanji: true)],
            senses: [.init(writings: ["字"], glosses: ["written only"]), .init(glosses: ["general"])])
        XCTAssertNil(entry.match("字"))
        XCTAssertEqual(entry.match("かな")?.definition, "general")
    }

    func testIncompleteSourceAndCancellationCannotProduceInstalledDatabase() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("partial.xml")
        let output = directory.appendingPathComponent("dictionary.sqlite")
        try Data("<JMdict>".utf8).write(to: source)
        XCTAssertThrowsError(try JMdictConverter.build(source: source, destination: output))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
        let cancellation = DictionaryCancellation()
        cancellation.cancel()
        XCTAssertThrowsError(try JMdictConverter.build(source: source, destination: output, cancellation: cancellation))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
        XCTAssertNil(try OfflineDictionary.info(at: output))
    }

    func testCancellationDuringIndexingAndSQLiteFullLeaveNoCandidate() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = root.appendingPathComponent("Data/JMdict/JMdict_e")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let output = directory.appendingPathComponent("new.sqlite")
        let token = DictionaryCancellation()
        XCTAssertThrowsError(try JMdictConverter.build(source: source, destination: output, cancellation: token) { _ in token.cancel() })
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
        // Exercise SQLite's real SQLITE_FULL path without filling the user's disk.
        XCTAssertThrowsError(try JMdictConverter.build(source: source, destination: output, maximumDatabasePages: 4))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
    }

    func testUnknownDatabaseSchemaRejected() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        defer { try? FileManager.default.removeItem(at: path) }
        let db = try DictionarySQLite(path, writable: true)
        try db.execute("PRAGMA user_version=99")
        XCTAssertThrowsError(try OfflineDictionary.info(at: path))
    }
}
