import Foundation
import XCTest
@testable import RicePaperCore

final class LinkedWordListTests: XCTestCase {
    func testUTF8BOMLineEndingsBlanksDuplicatesAndNoFinalNewline() throws {
        let words = try WordListParser.parse(Data("\u{feff}一\r\n 二 \r一\n\n三".utf8))
        XCTAssertEqual(words, ["一", "二", "三"])
    }

    func testRejectsEmptyInvalidEncodingControlCharactersAndOversize() {
        for data in [Data(), Data(" \n\t\r".utf8), Data([0xff, 0xfe]),
                     Data("word\0hidden".utf8), Data(String(repeating: "a", count: 513).utf8),
                     Data(repeating: 65, count: WordListParser.maximumBytes + 1)] {
            XCTAssertThrowsError(try WordListParser.parse(data))
        }
    }

    func testStabilityRequiresConsecutiveValidReadsAndResetsAfterFailure() {
        var stability = WordListStabilizer()
        XCTAssertNil(stability.observe(.success(["old"])))
        XCTAssertNil(stability.observe(.success(["new"])))
        XCTAssertEqual(stability.observe(.success(["new"])), ["new"])
        XCTAssertNil(stability.observe(.failure(WordListFileError.empty)))
        XCTAssertNil(stability.observe(.success(["new"])))
        XCTAssertEqual(stability.observe(.success(["new"])), ["new"])
    }

    func testAtomicReplacementDeletionInvalidEditsAndRecoveryAtLinkedPath() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("words.txt")
        var stability = WordListStabilizer()
        var lastGood = ["original"]
        func poll() {
            if let accepted = stability.observe(Result { try WordListParser.read(url) }) { lastGood = accepted }
        }
        try Data("first\nsecond".utf8).write(to: url, options: .atomic)
        poll(); poll()
        XCTAssertEqual(lastGood, ["first", "second"])
        try Data().write(to: url, options: .atomic)
        poll(); poll()
        XCTAssertEqual(lastGood, ["first", "second"])
        try FileManager.default.removeItem(at: url)
        poll()
        XCTAssertEqual(lastGood, ["first", "second"])
        try Data("replacement".utf8).write(to: url, options: .atomic)
        poll()
        XCTAssertEqual(lastGood, ["first", "second"])
        poll()
        XCTAssertEqual(lastGood, ["replacement"])
    }

    func testOldStateLoadsAndLinkedSnapshotSurvivesRelaunch() throws {
        let encoder = JSONEncoder()
        let old = try encoder.encode(AppState())
        XCTAssertNil(try JSONDecoder().decode(AppState.self, from: old).customList)
        var state = AppState()
        state.customList = LinkedWordList(url: URL(fileURLWithPath: "/tmp/words.txt"),
            fileBookmark: Data([1]), directoryBookmark: Data([2]), words: ["一", "二"])
        state.selectedList = LinkedWordList.listID
        state.progress[LinkedWordList.listID] = "二"
        try state.validate()
        let reloaded = try JSONDecoder().decode(AppState.self, from: encoder.encode(state))
        XCTAssertEqual(reloaded, state)
        XCTAssertEqual(WordSelection.current(words: ["一"], excluded: [], saved: "二"), "一")
    }
}
