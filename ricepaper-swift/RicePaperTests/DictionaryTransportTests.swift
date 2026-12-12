import Foundation
import XCTest
@testable import RicePaperCore

private final class StubDictionaryProtocol: URLProtocol, @unchecked Sendable {
    struct Response { var status = 200; var mime = "application/json"; var bytes = Data("{}".utf8); var length: Int?; var hangs = false }
    static var response = Response()
    static var started: (() -> Void)?
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "dictionary.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.started?()
        let response = Self.response
        if response.hangs { return }
        let headers = ["Content-Type": response.mime, "Content-Length": String(response.length ?? response.bytes.count)]
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: response.status,
            httpVersion: "HTTP/1.1", headerFields: headers)!, cacheStoragePolicy: .notAllowed)
        if !response.bytes.isEmpty { client?.urlProtocol(self, didLoad: response.bytes) }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class DictionaryTransportTests: XCTestCase {
    private let url = URL(string: "https://dictionary.test/data")!
    private func configuration() -> URLSessionConfiguration {
        let value = URLSessionConfiguration.ephemeral
        value.protocolClasses = [StubDictionaryProtocol.self]
        return value
    }
    override func tearDown() {
        StubDictionaryProtocol.response = .init()
        StubDictionaryProtocol.started = nil
        super.tearDown()
    }

    func testJSONTransportAcceptsJSONAndRejectsHTTPMimeAndLengthFailures() async throws {
        let result = try await CappedDictionaryRequest.fetch(url, configuration: configuration())
        XCTAssertEqual(result, Data("{}".utf8))
        for response in [StubDictionaryProtocol.Response(status: 429),
                         .init(mime: "text/html"),
                         .init(length: DictionaryConfiguration.maximumResponseBytes + 1)] {
            StubDictionaryProtocol.response = response
            do { _ = try await CappedDictionaryRequest.fetch(url, configuration: configuration()); XCTFail("Bad response accepted") }
            catch { XCTAssertTrue(error is DictionaryLookupError) }
        }
    }

    func testCancelledJSONRequestCompletesInsteadOfHanging() async throws {
        StubDictionaryProtocol.response = .init(hangs: true)
        let started = expectation(description: "Request started")
        StubDictionaryProtocol.started = { started.fulfill() }
        let task = Task { try await CappedDictionaryRequest.fetch(url, configuration: configuration()) }
        await fulfillment(of: [started], timeout: 3)
        task.cancel()
        do { _ = try await task.value; XCTFail("Cancelled request succeeded") } catch {}
    }

    func testCompleteByteCountStillRequiresXMLValidation() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        StubDictionaryProtocol.response = .init(mime: "application/octet-stream",
            bytes: Data(repeating: 65, count: Int(OfflineDictionaryConfiguration.sourceBytes)))
        let source = directory.appendingPathComponent("source.xml")
        try await OfflineDictionaryDownload.fetch(from: url, to: source, configuration: configuration(), progress: { _ in })
        let bytes = try FileManager.default.attributesOfItem(atPath: source.path)[.size] as? NSNumber
        XCTAssertEqual(bytes?.int64Value, OfflineDictionaryConfiguration.sourceBytes)
        let candidate = directory.appendingPathComponent("index.sqlite")
        XCTAssertThrowsError(try JMdictConverter.build(source: source, destination: candidate))
        XCTAssertFalse(FileManager.default.fileExists(atPath: candidate.path))
    }

    func testFailedOrTruncatedDownloadDoesNotProduceCandidateFile() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for response in [StubDictionaryProtocol.Response(status: 404, mime: "text/plain", bytes: Data("missing".utf8)),
                         .init(mime: "application/octet-stream", bytes: Data("partial".utf8), length: Int(OfflineDictionaryConfiguration.sourceBytes))] {
            StubDictionaryProtocol.response = response
            let file = directory.appendingPathComponent(UUID().uuidString)
            do {
                try await OfflineDictionaryDownload.fetch(from: url, to: file, configuration: configuration(), progress: { _ in })
                XCTFail("Incomplete source accepted")
            } catch {}
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        }
    }
}
