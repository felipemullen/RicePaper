import Foundation

// Direct data endpoint, not a manifest. Corrected by the user on 2026-12-11.
// Explicit download uses size, XML and SQLite validation. Checksum verification was waived by the user.
enum DictionaryConfiguration {
    static let onlineEndpoint = URL(string: "https://jisho.org/api/v1/search/words")!
    static let offlineArtifact = URL(string: "https://pub-f490cbf60cc34de296f990cf9bb34d0e.r2.dev/dictionary/JMdict_e_1_09")!
    static let maximumResponseBytes = 1024 * 1024
}

enum DictionaryLookupError: LocalizedError {
    case unavailable, invalidResponse, responseTooLarge, http(Int), offline
    var errorDescription: String? {
        switch self {
        case .unavailable: return "No exact dictionary match. The original word remains visible."
        case .invalidResponse: return "The dictionary response was invalid. The original word remains visible."
        case .responseTooLarge: return "The dictionary response exceeded the size limit."
        case .http(let code): return "Dictionary request failed (HTTP \(code)). Try again later."
        case .offline: return "No cached definition is available. Online lookup is off."
        }
    }
}

struct JishoResponse: Decodable {
    struct Meta: Decodable { var status: Int }
    struct Japanese: Decodable { var word: String?; var reading: String? }
    struct Sense: Decodable {
        var english_definitions: [String]
        var parts_of_speech: [String]
        var restrictions: [String]
    }
    struct Attribution: Decodable { var jmdict: Bool? }
    struct Entry: Decodable {
        var slug: String
        var is_common: Bool?
        var japanese: [Japanese]
        var senses: [Sense]
        var attribution: Attribution?
    }
    var meta: Meta
    var data: [Entry]

    func match(_ query: String) -> VocabularyEntry? {
        let candidates = data.filter { $0.attribution?.jmdict == true }.compactMap { entry -> (Entry, Japanese, Int)? in
            if let exact = entry.japanese.first(where: { $0.word == query }) { return (entry, exact, 0) }
            if let kana = entry.japanese.first(where: { $0.reading == query }) { return (entry, kana, 1) }
            return nil
        }.sorted {
            if $0.2 != $1.2 { return $0.2 < $1.2 }
            if $0.0.is_common != $1.0.is_common { return $0.0.is_common == true }
            return $0.0.slug < $1.0.slug
        }
        for (entry, japanese, _) in candidates {
            var seen = Set<String>()
            let definitions = entry.senses.filter {
                !$0.parts_of_speech.contains("Wikipedia definition") &&
                ($0.restrictions.isEmpty || $0.restrictions.contains(japanese.word ?? "") ||
                    $0.restrictions.contains(japanese.reading ?? ""))
            }.prefix(8).map { sense in
                sense.english_definitions.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(10).joined(separator: "; ")
            }.filter { !$0.isEmpty }.joined(separator: "\n")
            guard !definitions.isEmpty else { continue }
            let reading = String((japanese.reading ?? "").prefix(512))
            let romaji = RomajiConverter.convert(reading)
            return VocabularyEntry(word: query, reading: reading, romaji: romaji,
                definition: String(definitions.prefix(8192)), japaneseSentence: "", englishSentence: "")
        }
        return nil
    }
}

struct DictionaryCache: Codable {
    struct Record: Codable {
        var entry: VocabularyEntry?
        var fetched: Date
        var accessed: Date
        func valid(at date: Date) -> Bool {
            let age = date.timeIntervalSince(fetched)
            return age >= 0 && age < (entry == nil ? 600 : 30 * 86400)
        }
    }
    var version = 1
    var records: [String: Record] = [:]
    mutating func insert(_ entry: VocabularyEntry?, for word: String, at now: Date) {
        records[word] = Record(entry: entry, fetched: now, accessed: now)
        if records.count > 256 {
            let oldest = records.keys.sorted {
                let a = records[$0]!.accessed, b = records[$1]!.accessed
                return a == b ? $0 < $1 : a < b
            }
            for key in oldest.prefix(records.count - 256) { records.removeValue(forKey: key) }
        }
    }
}
