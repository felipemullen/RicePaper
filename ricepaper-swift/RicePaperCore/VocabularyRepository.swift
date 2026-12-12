import Foundation

struct LookupResult {
    var entry: VocabularyEntry?
    var cached: Bool
    var offline = false
    var cacheWarning: Bool = false
}

actor VocabularyRepository {
    typealias Transport = (URL) async throws -> Data
    private let cacheURL: URL
    private let offlineURL: URL
    private let transport: Transport
    private let clock: () -> Date
    private var cache = DictionaryCache()
    private var loaded = false
    private var nextRequest = Date.distantPast
    private var generation = 0

    init(cacheURL: URL, offlineURL: URL = OfflineDictionaryConfiguration.installedURL, transport: @escaping Transport = CappedDictionaryRequest.fetch,
         clock: @escaping () -> Date = Date.init) {
        self.cacheURL = cacheURL
        self.offlineURL = offlineURL
        self.transport = transport
        self.clock = clock
    }

    func lookup(_ word: String, allowNetwork: Bool, bypassCache: Bool = false) async throws -> LookupResult {
        try Task.checkCancellation()
        guard !word.isEmpty, word.count <= 512 else { throw DictionaryLookupError.unavailable }
        if let local = try installedLookup(word) { return local }
        if !loaded {
            loaded = true
            if let attributes = try? FileManager.default.attributesOfItem(atPath: cacheURL.path),
               (attributes[.size] as? NSNumber)?.intValue ?? Int.max <= 4 * 1024 * 1024,
               let data = try? Data(contentsOf: cacheURL),
               let saved = try? JSONDecoder().decode(DictionaryCache.self, from: data),
               saved.version == 1, saved.records.count <= 256 {
                cache = saved
            }
        }
        let now = clock()
        if var record = cache.records[word], (!bypassCache || !allowNetwork),
           record.valid(at: now) || (!allowNetwork && record.entry != nil) {
            record.accessed = now
            cache.records[word] = record
            return LookupResult(entry: record.entry, cached: true)
        }
        guard allowNetwork else { throw DictionaryLookupError.offline }
        let requestGeneration = generation
        while true {
            try Task.checkCancellation()
            let date = clock()
            let wait = max(0, nextRequest.timeIntervalSince(date))
            if wait == 0 {
                nextRequest = date.addingTimeInterval(1)
                break
            }
            try await Task.sleep(nanoseconds: UInt64(min(wait, 3600) * 1_000_000_000))
        }
        try Task.checkCancellation()
        if let local = try installedLookup(word) { return local }
        var components = URLComponents(url: DictionaryConfiguration.onlineEndpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "keyword", value: word)]
        do {
            let data = try await transport(components.url!)
            try Task.checkCancellation()
            if let local = try installedLookup(word) { return local }
            guard data.count <= DictionaryConfiguration.maximumResponseBytes else { throw DictionaryLookupError.responseTooLarge }
            let response = try JSONDecoder().decode(JishoResponse.self, from: data)
            guard response.meta.status == 200 else { throw DictionaryLookupError.invalidResponse }
            let entry = response.match(word)
            var warning = false
            if requestGeneration == generation {
                cache.insert(entry, for: word, at: clock())
                do {
                    try FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try JSONEncoder().encode(cache).write(to: cacheURL, options: .atomic)
                } catch { warning = true }
            }
            return LookupResult(entry: entry, cached: false, cacheWarning: warning)
        } catch {
            try Task.checkCancellation()
            if case DictionaryLookupError.http(429) = error { nextRequest = clock().addingTimeInterval(60) }
            if requestGeneration == generation, let stale = cache.records[word], stale.entry != nil {
                return LookupResult(entry: stale.entry, cached: true)
            }
            throw error
        }
    }

    private func installedLookup(_ word: String) throws -> LookupResult? {
        let url = offlineURL
        guard try OfflineDictionary.info(at: url) != nil else { return nil }
        return LookupResult(entry: try OfflineDictionary.lookup(word, at: url), cached: false, offline: true)
    }

    func clearCache() throws {
        generation += 1
        cache = DictionaryCache()
        loaded = true
        if FileManager.default.fileExists(atPath: cacheURL.path) { try FileManager.default.removeItem(at: cacheURL) }
    }
}
