import Foundation

// Callback-based URLSession keeps the app's macOS 11 deployment target.
// Each request has a serial delegate queue, an ephemeral session, and a hard body cap.
final class CappedDictionaryRequest: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Data, Error>?
    private var session: URLSession?
    private var cancelled = false
    private var bytes = Data()

    static func fetch(_ url: URL) async throws -> Data {
        try await fetch(url, configuration: .ephemeral)
    }

    static func fetch(_ url: URL, configuration: URLSessionConfiguration) async throws -> Data {
        let request = CappedDictionaryRequest()
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { request.start(url, configuration: configuration, continuation: $0) }
        }, onCancel: { request.cancel() })
    }

    private func start(_ url: URL, configuration: URLSessionConfiguration, continuation: CheckedContinuation<Data, Error>) {
        lock.lock()
        if cancelled {
            lock.unlock()
            continuation.resume(throwing: CancellationError())
            return
        }
        self.continuation = continuation
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 20
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: queue)
        self.session = session
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("RicePaper/0.1 (macOS dictionary lookup)", forHTTPHeaderField: "User-Agent")
        let task = session.dataTask(with: request)
        lock.unlock()
        task.resume()
    }

    private func cancel() {
        lock.lock()
        cancelled = true
        let session = session
        lock.unlock()
        session?.invalidateAndCancel()
    }

    private func finish(_ result: Result<Data, Error>) {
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

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            finish(.failure(DictionaryLookupError.http((response as? HTTPURLResponse)?.statusCode ?? 0)))
            completionHandler(.cancel)
            return
        }
        guard response.mimeType == "application/json" else {
            finish(.failure(DictionaryLookupError.invalidResponse)); completionHandler(.cancel); return
        }
        guard response.expectedContentLength <= DictionaryConfiguration.maximumResponseBytes else {
            finish(.failure(DictionaryLookupError.responseTooLarge)); completionHandler(.cancel); return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard bytes.count + data.count <= DictionaryConfiguration.maximumResponseBytes else {
            finish(.failure(DictionaryLookupError.responseTooLarge)); return
        }
        bytes.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error { finish(.failure(error)) }
        else { finish(.success(bytes)) }
    }
}
