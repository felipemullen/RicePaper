import Foundation

final class OfflineDictionaryDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var session: URLSession?
    private var cancelled = false
    private var destination: URL!
    private var progress: (Double) -> Void = { _ in }
    private var reported = -1

    static func fetch(to destination: URL, progress: @escaping (Double) -> Void) async throws {
        try await fetch(from: DictionaryConfiguration.offlineArtifact, to: destination, configuration: .ephemeral, progress: progress)
    }

    static func fetch(from url: URL, to destination: URL, configuration: URLSessionConfiguration,
                      progress: @escaping (Double) -> Void) async throws {
        let operation = OfflineDictionaryDownload()
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { operation.start(url, destination: destination, configuration: configuration, progress: progress, continuation: $0) }
        }, onCancel: { operation.cancel() })
    }
    private func start(_ url: URL, destination: URL, configuration: URLSessionConfiguration, progress: @escaping (Double) -> Void, continuation: CheckedContinuation<Void, Error>) {
        lock.lock()
        if cancelled { lock.unlock(); continuation.resume(throwing: CancellationError()); return }
        self.destination = destination
        self.progress = progress
        self.continuation = continuation
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 1800
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: queue)
        self.session = session
        let task = session.downloadTask(with: url)
        lock.unlock()
        task.resume()
    }
    private func cancel() {
        lock.lock(); cancelled = true; let session = session; lock.unlock()
        session?.invalidateAndCancel()
    }
    private func finish(_ result: Result<Void, Error>) {
        lock.lock()
        let continuation = continuation
        self.continuation = nil
        let session = session
        self.session = nil
        lock.unlock()
        continuation?.resume(with: result)
        session?.invalidateAndCancel()
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesWritten <= OfflineDictionaryConfiguration.sourceBytes,
              totalBytesExpectedToWrite < 0 || totalBytesExpectedToWrite == OfflineDictionaryConfiguration.sourceBytes else {
            finish(.failure(OfflineDictionaryError.invalidSource)); return
        }
        let fraction = Double(totalBytesWritten) / Double(OfflineDictionaryConfiguration.sourceBytes)
        if Int(fraction * 100) > reported { reported = Int(fraction * 100); progress(fraction) }
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        do {
            guard (downloadTask.response as? HTTPURLResponse)?.statusCode == 200,
                  (try FileManager.default.attributesOfItem(atPath: location.path)[.size] as? NSNumber)?.int64Value == OfflineDictionaryConfiguration.sourceBytes else {
                throw OfflineDictionaryError.invalidSource
            }
            try FileManager.default.moveItem(at: location, to: destination)
            finish(.success(()))
        } catch { finish(.failure(error)) }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error { finish(.failure(error)) }
    }
}
