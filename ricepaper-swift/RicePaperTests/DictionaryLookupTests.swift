import Foundation
import XCTest
@testable import RicePaperCore

final class DictionaryLookupTests: XCTestCase {
    private func response(_ entries: [[String: Any]]) throws -> JishoResponse {
        let bytes = try JSONSerialization.data(withJSONObject: ["meta": ["status": 200], "data": entries])
        return try JSONDecoder().decode(JishoResponse.self, from: bytes)
    }
    private func entry(word: String, reading: String = "ことば", common: Bool = true,
                       restrictions: [String] = [], wikipedia: Bool = false) -> [String: Any] {
        ["slug": word, "is_common": common, "japanese": [["word": word, "reading": reading]],
         "attribution": ["jmdict": true],
         "senses": [["english_definitions": ["a definition"],
                      "parts_of_speech": wikipedia ? ["Wikipedia definition"] : ["Noun"], "restrictions": restrictions]]]
    }

    func testExactMatchNeverAdoptsSubstringOrChangesOriginalText() throws {
        let parsed = try response([entry(word: "言葉遣い"), entry(word: "言葉")])
        XCTAssertEqual(parsed.match("言葉")?.word, "言葉")
        XCTAssertEqual(parsed.match("ことば")?.word, "ことば")
        XCTAssertNil(parsed.match("言"))
    }

    func testRestrictionsAndNonDictionaryDefinitionsAreExcluded() throws {
        let parsed = try response([entry(word: "語", restrictions: ["another reading"])])
        XCTAssertNil(parsed.match("語"))
        XCTAssertNil(try response([entry(word: "語", wikipedia: true)]).match("語"))
        var foreign = entry(word: "語")
        foreign["attribution"] = ["jmdict": false]
        XCTAssertNil(try response([foreign]).match("語"))
    }

    func testCacheBoundsAndNegativeExpiry() throws {
        var cache = DictionaryCache()
        let now = Date(timeIntervalSince1970: 1_000_000)
        for index in 0..<300 {
            cache.insert(.raw(String(index)), for: String(index), at: now.addingTimeInterval(Double(index)))
        }
        XCTAssertEqual(cache.records.count, 256)
        XCTAssertNil(cache.records["0"])
        XCTAssertNotNil(cache.records["299"])
        let fetched = now.addingTimeInterval(300)
        cache.insert(nil, for: "missing", at: fetched)
        let negative = try XCTUnwrap(cache.records["missing"])
        XCTAssertTrue(negative.valid(at: fetched.addingTimeInterval(599)))
        XCTAssertFalse(negative.valid(at: fetched.addingTimeInterval(600)))
        XCTAssertFalse(negative.valid(at: fetched.addingTimeInterval(-1)))
    }

    func testCacheRoundTripAndLocalRomajiConventions() throws {
        var cache = DictionaryCache()
        cache.insert(.raw("言葉"), for: "言葉", at: Date())
        let copy = try JSONDecoder().decode(DictionaryCache.self, from: JSONEncoder().encode(cache))
        XCTAssertEqual(copy.records["言葉"]?.entry?.word, "言葉")
        XCTAssertEqual(RomajiConverter.convert("ことば"), "kotoba")
        XCTAssertEqual(RomajiConverter.convert("がっこう"), "gakkou")
        XCTAssertEqual(RomajiConverter.convert("チョー"), "choo")
        XCTAssertEqual(RomajiConverter.convert("ーっ?"), "ーっ?")
    }
}
