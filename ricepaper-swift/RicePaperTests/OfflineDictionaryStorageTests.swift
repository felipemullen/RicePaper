import Foundation
import XCTest
@testable import RicePaperCore

final class OfflineDictionaryStorageTests: XCTestCase {
    func testDiskExhaustionAndInvalidReplacementPreserveOldInstallation() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        XCTAssertThrowsError(try OfflineDictionaryStorage.prepare(directory, availableBytes: 0))
        let installed = directory.appendingPathComponent("installed.sqlite")
        let staged = directory.appendingPathComponent("new.sqlite")
        try Data("valid-old-fixture".utf8).write(to: installed)
        try Data("invalid-new-fixture".utf8).write(to: staged)
        XCTAssertThrowsError(try OfflineDictionaryStorage.install(staged, at: installed, cancellation: DictionaryCancellation()))
        XCTAssertEqual(try String(contentsOf: installed), "valid-old-fixture")
        XCTAssertTrue(FileManager.default.fileExists(atPath: staged.path))
    }

    func testCancellationAtomicReplacementOldReadersAndRemoval() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let installed = directory.appendingPathComponent("installed.sqlite"), staged = directory.appendingPathComponent("new.sqlite")
        try Data("old".utf8).write(to: installed); try Data("new".utf8).write(to: staged)
        let token = DictionaryCancellation(); token.cancel()
        XCTAssertThrowsError(try OfflineDictionaryStorage.install(staged, at: installed, cancellation: token, validate: { _ in }))
        XCTAssertEqual(try String(contentsOf: installed), "old")
        let oldReader = try FileHandle(forReadingFrom: installed)
        defer { try? oldReader.close() }
        try OfflineDictionaryStorage.install(staged, at: installed, cancellation: DictionaryCancellation(), validate: { _ in })
        XCTAssertEqual(try String(contentsOf: installed), "new")
        XCTAssertEqual(String(data: try oldReader.readToEnd() ?? Data(), encoding: .utf8), "old")
        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.path))
        try OfflineDictionaryStorage.remove(installed)
        try OfflineDictionaryStorage.remove(installed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: installed.path))
    }
}
