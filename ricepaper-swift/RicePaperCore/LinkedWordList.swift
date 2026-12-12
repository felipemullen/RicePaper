import Foundation

struct LinkedWordList: Codable, Equatable {
    static let listID = "custom"
    var url: URL
    var fileBookmark: Data
    var directoryBookmark: Data
    var words: [String] // Last valid content, retained through deletion, invalid edits, and relaunch.
}

enum WordListFileError: LocalizedError {
    case tooLarge, invalidEncoding, invalidContent, empty, needsRelink
    var errorDescription: String? {
        switch self {
        case .tooLarge: return "The word list exceeds the 2 MB limit. Keeping the last valid list."
        case .invalidEncoding: return "The word list must use UTF-8 text. Keeping the last valid list."
        case .invalidContent: return "The word list contains invalid control characters or an overlong entry. Keeping the last valid list."
        case .empty: return "The word list is empty. Keeping the last valid list."
        case .needsRelink: return "File access needs renewal. Choose Relink File; the last valid list is still available."
        }
    }
}

enum WordListParser {
    static let maximumBytes = 2 * 1024 * 1024
    static func read(_ url: URL) throws -> [String] {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey])
        guard values.isRegularFile == true else { throw WordListFileError.invalidContent }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var bytes = Data()
        while bytes.count <= maximumBytes {
            let chunk = try handle.read(upToCount: min(64 * 1024, maximumBytes + 1 - bytes.count)) ?? Data()
            if chunk.isEmpty { break }
            bytes.append(chunk)
        }
        return try parse(bytes)
    }

    static func parse(_ data: Data) throws -> [String] {
        guard data.count <= maximumBytes else { throw WordListFileError.tooLarge }
        guard var text = String(data: data, encoding: .utf8) else { throw WordListFileError.invalidEncoding }
        if text.hasPrefix("\u{feff}") { text.removeFirst() }
        text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        guard !text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) && $0 != "\n" && $0 != "\t" }) else {
            throw WordListFileError.invalidContent
        }
        var seen = Set<String>()
        var result: [String] = []
        for line in text.components(separatedBy: "\n") {
            let word = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard word.count <= 512 else { throw WordListFileError.invalidContent }
            if !word.isEmpty && seen.insert(word).inserted { result.append(word) }
        }
        guard !result.isEmpty else { throw WordListFileError.empty }
        return result
    }
}

// Require two consecutive equal valid reads, so transient writes never replace the last good list.
struct WordListStabilizer {
    private var candidate: [String]?
    mutating func observe(_ result: Result<[String], Error>) -> [String]? {
        switch result {
        case .failure: candidate = nil; return nil
        case .success(let words):
            defer { candidate = words }
            return candidate == words ? words : nil
        }
    }
}
