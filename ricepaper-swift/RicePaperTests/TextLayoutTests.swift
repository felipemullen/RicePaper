import AppKit
import XCTest
@testable import RicePaperCore

final class TextLayoutTests: XCTestCase {
    func testEveryAnchorAndLongTextKeepAllEnabledFieldsWithinBounds() async {
        await MainActor.run {
            let entry = VocabularyEntry(word: "言葉", reading: "ことば", romaji: "kotoba",
                definition: String(repeating: "A very long definition; ", count: 1000),
                japaneseSentence: String(repeating: "新しい言葉を覚えます。", count: 100),
                englishSentence: String(repeating: "I learn a new word. ", count: 100))
            for size in [NSSize(width: 800, height: 500), NSSize(width: 1440, height: 900), NSSize(width: 3840, height: 2160)] {
                for anchor in TextAnchor.allCases {
                    var preferences = TextPreferences()
                    preferences.anchor = anchor
                    let layout = VocabularyTextLayout.make(entry: entry, preferences: preferences,
                        bounds: NSRect(origin: .zero, size: size))
                    XCTAssertEqual(layout.blocks.count, 6)
                    XCTAssertTrue(layout.blocks.contains(where: \.truncated))
                    for block in layout.blocks {
                        XCTAssertGreaterThan(block.frame.height, 0)
                        XCTAssertTrue(layout.safeBounds.insetBy(dx: -0.1, dy: -0.1).contains(block.frame), "\(anchor): \(block.frame)")
                    }
                    for pair in zip(layout.blocks, layout.blocks.dropFirst()) {
                        XCTAssertLessThanOrEqual(pair.0.frame.maxY, pair.1.frame.minY)
                    }
                }
            }
        }
    }

    func testHiddenContentAndMissingEntryAreBlank() async {
        await MainActor.run {
            let bounds = NSRect(x: 0, y: 0, width: 800, height: 500)
            var preferences = TextPreferences()
            preferences.word = false; preferences.reading = false; preferences.romaji = false
            preferences.definition = false; preferences.japaneseSentence = false; preferences.englishSentence = false
            XCTAssertTrue(VocabularyTextLayout.make(entry: .raw("語"), preferences: preferences, bounds: bounds).blocks.isEmpty)
            XCTAssertTrue(VocabularyTextLayout.make(entry: nil, preferences: TextPreferences(), bounds: bounds).blocks.isEmpty)
        }
    }

    func testShortTextUsesIntrinsicWidthForRightAnchor() async {
        await MainActor.run {
            var preferences = TextPreferences()
            preferences.anchor = .bottomRight
            let layout = VocabularyTextLayout.make(entry: .raw("語"), preferences: preferences,
                bounds: NSRect(x: 0, y: 0, width: 1440, height: 900))
            XCTAssertEqual(layout.blocks.count, 1)
            if let block = layout.blocks.first {
                XCTAssertLessThan(block.frame.width, 560)
                XCTAssertEqual(block.frame.maxX, layout.safeBounds.maxX, accuracy: 0.1)
                XCTAssertEqual(block.frame.maxY, layout.safeBounds.maxY, accuracy: 0.1)
            }
        }
    }
}
