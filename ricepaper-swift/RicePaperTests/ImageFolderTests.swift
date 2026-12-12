import Foundation
import XCTest
@testable import RicePaperCore

final class ImageFolderTests: XCTestCase {
    func testStableNumericOrderWrapAndMissingCurrent() {
        let images = ImageFolderReader.ordered(["10.png", "2.png", "1.png"].map { URL(fileURLWithPath: "/tmp/" + $0) })
        XCTAssertEqual(images.map(\.lastPathComponent), ["1.png", "2.png", "10.png"])
        XCTAssertEqual(ImageFolderReader.next(in: images, currentFilename: "10.png"), images.first)
        XCTAssertEqual(ImageFolderReader.next(in: images, currentFilename: "deleted.png"), images.first)
        XCTAssertNil(ImageFolderReader.next(in: [], currentFilename: nil))
        XCTAssertEqual(ImageFolderReader.next(in: [images[0]], currentFilename: "1.png"), images[0])
    }

    func testFolderSkipsNestedHiddenSymlinkAndCorruptFilesAndReflectsDeletion() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let fixture = root.appendingPathComponent("RicePaper/Resources/Assets.xcassets/AppIcon.appiconset/RicePaper16x16.png")
        for name in ["2.png", "10.png", ".hidden.png"] {
            try FileManager.default.copyItem(at: fixture, to: directory.appendingPathComponent(name))
        }
        let nested = directory.appendingPathComponent("nested")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: fixture, to: nested.appendingPathComponent("nested.png"))
        try FileManager.default.createSymbolicLink(at: directory.appendingPathComponent("link.png"), withDestinationURL: fixture)
        try Data("broken".utf8).write(to: directory.appendingPathComponent("broken.png"))
        let snapshot = try ImageFolderReader.scan(directory)
        XCTAssertEqual(snapshot.images.map(\.lastPathComponent), ["2.png", "10.png"])
        XCTAssertEqual(snapshot.skipped, 2)
        try FileManager.default.removeItem(at: directory.appendingPathComponent("2.png"))
        XCTAssertEqual(try ImageFolderReader.scan(directory, previous: snapshot).images.map(\.lastPathComponent), ["10.png"])
        try FileManager.default.removeItem(at: directory.appendingPathComponent("10.png"))
        XCTAssertTrue(try ImageFolderReader.scan(directory).images.isEmpty)
        XCTAssertThrowsError(try ImageFolderReader.scan(directory.appendingPathComponent("missing")))
    }

    func testAdvancesAndRetriesPreserveFirstOriginalAndCrashOwnership() {
        let options = WallpaperOptions(scaling: 3, clipping: true)
        func state(_ name: String) -> WallpaperState { WallpaperState(url: URL(fileURLWithPath: "/" + name), options: options) }
        let original = state("original.jpg"), first = state("1.jpg"), second = state("2.jpg"), third = state("3.jpg")
        let record = WallpaperRecord(displayID: "display", original: original,
            originalBookmark: Data([1]), applied: first, appliedBookmark: Data([2]))
        var advanced = record.advancing(to: second, bookmark: Data([3]))
        XCTAssertEqual(advanced.original, original)
        XCTAssertTrue(advanced.owns(first))
        XCTAssertTrue(advanced.owns(second))
        let retry = advanced.advancing(to: second, bookmark: Data([3]), current: first)
        XCTAssertTrue(retry.owns(first))
        advanced.previousApplied = nil
        XCTAssertFalse(advanced.owns(first))
        advanced = advanced.advancing(to: third, bookmark: Data([4]))
        XCTAssertEqual(advanced.original, original)
        XCTAssertEqual(advanced.originalBookmark, Data([1]))
        XCTAssertFalse(advanced.owns(state("manual.jpg")))
    }

    func testFolderPersistenceAndUnsupportedSchemaRetention() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ImageFolderStore(url: directory.appendingPathComponent("folder.json"))
        XCTAssertEqual(try store.load(), ImageFolderState())
        var state = ImageFolderState()
        state.folder = LinkedImageFolder(url: directory, bookmark: Data([1]))
        state.currentFilename = "2.png"
        try store.save(state)
        XCTAssertEqual(try store.load(), state)
        state.version = 99
        let bytes = try JSONEncoder().encode(state)
        try bytes.write(to: store.url)
        XCTAssertThrowsError(try store.load())
        XCTAssertEqual(try Data(contentsOf: store.url), bytes)
    }
}
