import Foundation

struct VocabularyEntry: Codable, Equatable {
    var word: String
    var reading: String
    var romaji: String
    var definition: String
    var japaneseSentence: String
    var englishSentence: String

    static func raw(_ word: String) -> VocabularyEntry {
        VocabularyEntry(word: word, reading: "", romaji: "", definition: "",
                        japaneseSentence: "", englishSentence: "")
    }
}

struct BundledWordList: Codable, Identifiable {
    var id: String
    var name: String
    var words: [String]
}

struct BundledContent: Codable {
    var version: Int
    var lists: [BundledWordList]
    var vocabulary: [VocabularyEntry]

    func validate() throws {
        guard version == 1, !lists.isEmpty,
              Set(lists.map(\.id)).count == lists.count,
              lists.allSatisfy({ !$0.words.isEmpty && !$0.id.isEmpty &&
                  $0.words.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) &&
                  Set($0.words).count == $0.words.count }),
              Set(vocabulary.map(\.word)).count == vocabulary.count else {
            throw StateFailure.invalidContent
        }
    }
}

enum TextAnchor: Int, Codable, CaseIterable, Identifiable {
    case topLeft, topCenter, topRight, centerLeft, center, centerRight, bottomLeft, bottomCenter, bottomRight
    var id: Int { rawValue }
    var name: String {
        ["Top left", "Top center", "Top right", "Center left", "Center", "Center right",
         "Bottom left", "Bottom center", "Bottom right"][rawValue]
    }
}

enum TextAppearance: String, Codable, CaseIterable, Identifiable {
    case light, dark, backed
    var id: String { rawValue }
    var title: String {
        switch self {
        case .light: return "Light text"
        case .dark: return "Dark text"
        case .backed: return "Light text with dark backing"
        }
    }
}

struct TextPreferences: Codable, Equatable {
    var word = true
    var reading = false
    var romaji = false
    var definition = false
    var japaneseSentence = true
    var englishSentence = true
    var anchor = TextAnchor.topLeft
    var primaryScale = 0.75
    var secondaryScale = 0.75
    var appearance: TextAppearance?
}

struct AppState: Codable, Equatable {
    var version = 1
    var selectedList = "MostFrequent1000"
    var randomOrder = false
    var text = TextPreferences()
    var excluded: [String] = []
    var progress: [String: String] = [:]
    var customList: LinkedWordList?
    var wordSchedule: StreamSchedule?
    var onlineLookupEnabled: Bool?
    var applicationPreferences: ApplicationPreferences?

    func validate() throws {
        try wordSchedule?.validate()
        guard version == 1, !selectedList.isEmpty,
              text.primaryScale.isFinite, (0.5...1).contains(text.primaryScale),
              text.secondaryScale.isFinite, (0.5...1).contains(text.secondaryScale),
              Set(excluded).count == excluded.count,
              customList.map({ $0.url.isFileURL && !$0.words.isEmpty &&
                  $0.words.count <= WordListParser.maximumBytes &&
                  Set($0.words).count == $0.words.count &&
                  $0.words.allSatisfy { !$0.isEmpty && $0.count <= 512 } }) ?? true else { throw StateFailure.invalidState }
    }
}

enum StateFailure: LocalizedError {
    case invalidState, invalidContent
    var errorDescription: String? {
        switch self {
        case .invalidState: return "Saved settings are invalid or use an unsupported version. The file has been left untouched; changes are disabled."
        case .invalidContent: return "Bundled vocabulary could not be validated."
        }
    }
}

struct AppStateStore {
    var url: URL
    func load() throws -> AppState {
        guard FileManager.default.fileExists(atPath: url.path) else { return AppState() }
        let state = try JSONDecoder().decode(AppState.self, from: Data(contentsOf: url))
        try state.validate()
        return state
    }
    func save(_ state: AppState) throws {
        try state.validate()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(state).write(to: url, options: .atomic)
    }
}

// Store stable words rather than indices; shrinking/reordered lists cannot invalidate an index.
enum WordSelection {
    static func current(words: [String], excluded: Set<String>, saved: String?) -> String? {
        if let saved = saved, words.contains(saved), !excluded.contains(saved) { return saved }
        return words.first { !excluded.contains($0) }
    }

    static func next(words: [String], excluded: Set<String>, current: String?, random: Bool,
                     choose: (Int) -> Int = { Int.random(in: 0..<$0) }) -> String? {
        let eligible = words.filter { !excluded.contains($0) }
        guard !eligible.isEmpty else { return nil }
        guard let current = current else { return eligible.first }
        if random {
            let candidates = eligible.filter { $0 != current }
            guard !candidates.isEmpty else { return eligible.first }
            return candidates[choose(candidates.count)]
        }
        guard let index = words.firstIndex(of: current) else { return eligible.first }
        for offset in 1...words.count {
            let value = words[(index + offset) % words.count]
            if !excluded.contains(value) { return value }
        }
        return nil
    }
}
