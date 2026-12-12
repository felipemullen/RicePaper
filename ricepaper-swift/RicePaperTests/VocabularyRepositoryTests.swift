import Foundation
import SQLite3
import XCTest
@testable import RicePaperCore

private actor ProviderProbe {
    var calls = 0
    func record() { calls += 1 }
}
private actor PausedProvider {
    var continuation: CheckedContinuation<Data, Never>?
    var waiter: CheckedContinuation<Void, Never>?
    func fetch() async -> Data {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            waiter?.resume(); waiter = nil
        }
    }
    func waitForRequest() async {
        if continuation != nil { return }
        await withCheckedContinuation { waiter = $0 }
    }
    func finish(_ data: Data) { continuation?.resume(returning: data); continuation = nil }
}

final class VocabularyRepositoryTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func response() -> Data {
        Data(#"{"meta":{"status":200},"data":[{"slug":"語","is_common":true,"japanese":[{"word":"語","reading":"ご"}],"attribution":{"jmdict":true},"senses":[{"english_definitions":["word"],"parts_of_speech":["Noun"],"restrictions":[]}]}]}"#.utf8)
    }

    func testCacheSurvivesRepositoryRelaunchWithoutProviderCalls() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let probe = ProviderProbe()
        let bytes = response()
        let cache = directory.appendingPathComponent("cache.json"), offline = directory.appendingPathComponent("missing.sqlite")
        let first = VocabularyRepository(cacheURL: cache, offlineURL: offline, transport: { _ in await probe.record(); return bytes })
        let result = try await first.lookup("語", allowNetwork: true)
        XCTAssertEqual(result.entry?.definition, "word")
        let second = VocabularyRepository(cacheURL: cache, offlineURL: offline, transport: { _ in await probe.record(); throw DictionaryLookupError.http(500) })
        let cached = try await second.lookup("語", allowNetwork: false)
        XCTAssertTrue(cached.cached)
        XCTAssertEqual(cached.entry?.reading, "ご")
        let calls = await probe.calls
        XCTAssertEqual(calls, 1)
    }

    func testCacheClearDuringRequestCannotResurrectDiskCache() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let gate = PausedProvider()
        let cache = directory.appendingPathComponent("cache.json")
        let repository = VocabularyRepository(cacheURL: cache, offlineURL: directory.appendingPathComponent("missing.sqlite"),
            transport: { _ in await gate.fetch() })
        let task = Task { try await repository.lookup("語", allowNetwork: true) }
        await gate.waitForRequest()
        try await repository.clearCache()
        await gate.finish(response())
        _ = try await task.value
        XCTAssertFalse(FileManager.default.fileExists(atPath: cache.path))
        do { _ = try await repository.lookup("語", allowNetwork: false); XCTFail("Cleared result must not reappear") }
        catch { XCTAssertTrue(error is DictionaryLookupError) }
    }

    func testOfflineMissNeverInvokesProviderOrOnlineCache() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let offline = directory.appendingPathComponent("offline.sqlite")
        // A minimal accepted lookup schema; full generated-artifact validation is exercised by the pipeline.
        let db = try DictionarySQLite(offline, writable: true)
        try db.execute("PRAGMA user_version=1; CREATE TABLE metadata(key TEXT PRIMARY KEY,value TEXT); INSERT INTO metadata VALUES('snapshot','2025-12-16'),('entries','214491'),('sourceBytes','61415643'); CREATE TABLE entries(id INTEGER PRIMARY KEY,payload BLOB); CREATE TABLE terms(term TEXT,entryID INTEGER,kind INTEGER,common INTEGER);")
        let probe = ProviderProbe()
        let repository = VocabularyRepository(cacheURL: directory.appendingPathComponent("cache.json"), offlineURL: offline,
            transport: { _ in await probe.record(); throw DictionaryLookupError.http(500) })
        let result = try await repository.lookup("unmatched", allowNetwork: true)
        XCTAssertTrue(result.offline)
        XCTAssertNil(result.entry)
        let calls = await probe.calls
        XCTAssertEqual(calls, 0)
    }

    func testCorruptInstalledDatabaseFailsClosedAndOversizeResponseIsRejected() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let offline = directory.appendingPathComponent("offline.sqlite")
        try Data("corrupt".utf8).write(to: offline)
        let probe = ProviderProbe()
        let repository = VocabularyRepository(cacheURL: directory.appendingPathComponent("cache.json"), offlineURL: offline,
            transport: { _ in await probe.record(); return Data() })
        do { _ = try await repository.lookup("語", allowNetwork: true); XCTFail("Corrupt installation must fail closed") } catch {}
        let calls = await probe.calls
        XCTAssertEqual(calls, 0)
        try FileManager.default.removeItem(at: offline)
        let oversized = VocabularyRepository(cacheURL: directory.appendingPathComponent("other.json"), offlineURL: offline,
            transport: { _ in Data(repeating: 65, count: DictionaryConfiguration.maximumResponseBytes + 1) })
        do { _ = try await oversized.lookup("語", allowNetwork: true); XCTFail("Oversized JSON must be rejected") }
        catch { XCTAssertTrue(error is DictionaryLookupError) }
    }
}
