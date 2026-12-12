import Foundation
import XCTest
@testable import RicePaperCore

final class AppStateTests: XCTestCase {
    func testActualBundledArtifactDecodesAndHasUsableLists() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let content = try JSONDecoder().decode(BundledContent.self,
            from: Data(contentsOf: root.appendingPathComponent("RicePaper/Resources/content.json")))
        try content.validate()
        XCTAssertEqual(content.lists.count, 9)
        XCTAssertTrue(content.lists.contains { $0.id == AppState().selectedList })
        XCTAssertFalse(content.vocabulary.isEmpty)
        for list in content.lists {
            XCTAssertEqual(WordSelection.current(words: list.words, excluded: [], saved: nil), list.words.first)
        }
    }

    func testFreshDefaultsAndFirstWord() {
        let state = AppState()
        XCTAssertEqual(state.selectedList, "MostFrequent1000")
        XCTAssertFalse(state.randomOrder)
        XCTAssertEqual(state.text.primaryScale, 0.75)
        XCTAssertEqual(state.text.secondaryScale, 0.75)
        XCTAssertEqual(state.text.anchor, .topLeft)
        XCTAssertEqual(WordSelection.current(words: ["first", "second"], excluded: [], saved: nil), "first")
    }

    func testOrderedWrapAndExcludedCurrent() {
        XCTAssertEqual(WordSelection.next(words: ["a", "b", "c"], excluded: [], current: "c", random: false), "a")
        XCTAssertEqual(WordSelection.next(words: ["a", "b", "c"], excluded: ["a", "b"], current: "a", random: false), "c")
        XCTAssertEqual(WordSelection.current(words: ["a"], excluded: [], saved: "removed"), "a")
        XCTAssertNil(WordSelection.current(words: [], excluded: [], saved: "old"))
        XCTAssertNil(WordSelection.next(words: ["a"], excluded: ["a"], current: "a", random: false))
    }

    func testRandomAvoidsRepeatAndHandlesSingleEligibleWord() {
        for index in 0..<2 {
            let next = WordSelection.next(words: ["a", "b", "c"], excluded: [], current: "b", random: true, choose: { _ in index })
            XCTAssertNotEqual(next, "b")
        }
        XCTAssertEqual(WordSelection.next(words: ["a", "b"], excluded: ["b"], current: "a", random: true), "a")
        XCTAssertNil(WordSelection.next(words: ["a"], excluded: ["a"], current: "a", random: true))
    }

    func testStateRoundTripAndInvalidStatePreservesSavedData() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AppStateStore(url: directory.appendingPathComponent("settings.json"))
        XCTAssertEqual(try store.load(), AppState())
        var state = AppState()
        state.progress = ["MostFrequent1000": "言う"]
        state.excluded = ["事"]
        state.text.anchor = .bottomRight
        try store.save(state)
        XCTAssertEqual(try store.load(), state)
        var invalid = state
        invalid.text.primaryScale = 2
        XCTAssertThrowsError(try store.save(invalid))
        XCTAssertEqual(try store.load(), state)
        let future = Data("{\"version\":99}".utf8)
        try future.write(to: store.url)
        XCTAssertThrowsError(try store.load())
        XCTAssertEqual(try Data(contentsOf: store.url), future)
    }

    func testBundledContentIsValidatedAndRawFallbackRetainsWord() throws {
        let entry = VocabularyEntry.raw("未知")
        XCTAssertEqual(entry.word, "未知")
        XCTAssertEqual(entry.definition, "")
        let list = BundledWordList(id: "test", name: "Test", words: ["a"])
        XCTAssertNoThrow(try BundledContent(version: 1, lists: [list], vocabulary: [entry]).validate())
        XCTAssertThrowsError(try BundledContent(version: 1, lists: [list, list], vocabulary: []).validate())
        XCTAssertThrowsError(try BundledContent(version: 1, lists: [list], vocabulary: [entry, entry]).validate())
    }
}
