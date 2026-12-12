import Foundation
import SQLite3

struct OfflineDictionaryInfo {
    var version: String
    var bytes: Int64
    var entries: Int
}

enum OfflineDictionaryError: LocalizedError {
    case invalidSource, invalidDatabase, insufficientSpace, databaseWrite, unsupportedSchema
    var errorDescription: String? {
        switch self {
        case .invalidSource: return "The downloaded dictionary is incomplete or invalid. The existing dictionary was retained."
        case .invalidDatabase: return "The offline dictionary could not be validated. Remove or reinstall it; online lookup remains paused while it is present."
        case .insufficientSpace: return "Not enough free disk space to download and index the dictionary."
        case .databaseWrite: return "The offline dictionary could not be written. Check available disk space and retry."
        case .unsupportedSchema: return "This offline dictionary uses an unsupported format. Remove or reinstall it."
        }
    }
}

enum OfflineDictionaryConfiguration {
    static let schema = 1
    static let sourceBytes: Int64 = 61_415_643
    static let entryCount = 214_491
    static let snapshot = "2025-12-16"
    static let minimumFreeBytes: Int64 = 512 * 1024 * 1024
    static var directory: URL { RicePaperPaths.offlineDictionaryDirectory }
    static var installedURL: URL { directory.appendingPathComponent("dictionary.sqlite") }
}

struct JMdictEntry: Codable {
    struct Writing: Codable { var text = ""; var common = false }
    struct Reading: Codable {
        var text = ""
        var common = false
        var noKanji = false
        var restrictions: [String] = []
    }
    struct Sense: Codable {
        var readings: [String] = []
        var writings: [String] = []
        var glosses: [String] = []
    }
    var id: Int64 = 0
    var writings: [Writing] = []
    var readings: [Reading] = []
    var senses: [Sense] = []

    func match(_ query: String) -> VocabularyEntry? {
        var pairs: [(String?, Reading)] = []
        if writings.contains(where: { $0.text == query }) {
            pairs = readings.filter { !$0.noKanji && ($0.restrictions.isEmpty || $0.restrictions.contains(query)) }
                .sorted { $0.common && !$1.common }.map { (query, $0) }
        } else {
            for reading in readings where reading.text == query {
                let compatible = writings.filter { !reading.noKanji &&
                    (reading.restrictions.isEmpty || reading.restrictions.contains($0.text)) }
                    .sorted { $0.common && !$1.common }
                if reading.noKanji || writings.isEmpty { pairs.append((nil, reading)) }
                else { pairs += compatible.map { ($0.text, reading) } }
            }
        }
        for (writing, reading) in pairs {
            var seen = Set<String>()
            let definitions = senses.filter {
                ($0.readings.isEmpty || $0.readings.contains(reading.text)) &&
                ($0.writings.isEmpty || writing.map($0.writings.contains) == true)
            }.flatMap(\.glosses).filter { !$0.isEmpty && seen.insert($0).inserted }
            guard !definitions.isEmpty else { continue }
            return VocabularyEntry(word: query, reading: reading.text, romaji: RomajiConverter.convert(reading.text),
                definition: String(definitions.prefix(40).joined(separator: "; ").prefix(8192)),
                japaneseSentence: "", englishSentence: "")
        }
        return nil
    }
}

final class DictionarySQLite {
    let handle: OpaquePointer
    static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    init(_ url: URL, writable: Bool = false) throws {
        var pointer: OpaquePointer?
        let flags = writable ? SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE : SQLITE_OPEN_READONLY
        guard sqlite3_open_v2(url.path, &pointer, flags | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let handle = pointer else {
            if let pointer = pointer { sqlite3_close(pointer) }
            throw OfflineDictionaryError.invalidDatabase
        }
        self.handle = handle
        sqlite3_busy_timeout(handle, 2000)
    }
    deinit { sqlite3_close(handle) }
    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw OfflineDictionaryError.databaseWrite }
    }
    func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement = statement else {
            throw OfflineDictionaryError.invalidDatabase
        }
        return statement
    }
    func text(_ sql: String) throws -> String {
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let bytes = sqlite3_column_text(statement, 0) else {
            throw OfflineDictionaryError.invalidDatabase
        }
        return String(cString: bytes)
    }
}

enum OfflineDictionary {
    static func info(at url: URL, fullValidation: Bool = false) throws -> OfflineDictionaryInfo? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let db = try DictionarySQLite(url)
        guard try db.text("PRAGMA user_version") == String(OfflineDictionaryConfiguration.schema) else {
            throw OfflineDictionaryError.unsupportedSchema
        }
        guard try db.text("SELECT value FROM metadata WHERE key='snapshot'") == OfflineDictionaryConfiguration.snapshot,
              try db.text("SELECT value FROM metadata WHERE key='entries'") == String(OfflineDictionaryConfiguration.entryCount),
              try db.text("SELECT value FROM metadata WHERE key='sourceBytes'") == String(OfflineDictionaryConfiguration.sourceBytes) else {
            throw OfflineDictionaryError.invalidDatabase
        }
        if fullValidation {
            guard try db.text("PRAGMA quick_check") == "ok",
                  try db.text("SELECT count(*) FROM entries") == String(OfflineDictionaryConfiguration.entryCount),
                  Int(try db.text("SELECT count(*) FROM terms")) ?? 0 >= OfflineDictionaryConfiguration.entryCount else {
                throw OfflineDictionaryError.invalidDatabase
            }
        }
        // Verify the lookup schema too, even when only inspecting metadata.
        let schema = try db.prepare("SELECT e.payload FROM terms t JOIN entries e ON e.id=t.entryID WHERE t.term=? ORDER BY t.kind,t.common DESC,t.entryID LIMIT 64")
        sqlite3_finalize(schema)
        let bytes = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
        return OfflineDictionaryInfo(version: OfflineDictionaryConfiguration.snapshot, bytes: bytes,
                                     entries: OfflineDictionaryConfiguration.entryCount)
    }

    static func lookup(_ query: String, at url: URL) throws -> VocabularyEntry? {
        let db = try DictionarySQLite(url)
        let statement = try db.prepare("SELECT e.payload FROM terms t JOIN entries e ON e.id=t.entryID WHERE t.term=? ORDER BY t.kind,t.common DESC,t.entryID LIMIT 64")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, query, -1, DictionarySQLite.transient)
        var step = sqlite3_step(statement)
        while step == SQLITE_ROW {
            guard let blob = sqlite3_column_blob(statement, 0) else { throw OfflineDictionaryError.invalidDatabase }
            let length = Int(sqlite3_column_bytes(statement, 0))
            guard length > 0, length < 1024 * 1024 else { throw OfflineDictionaryError.invalidDatabase }
            let entry = try JSONDecoder().decode(JMdictEntry.self, from: Data(bytes: blob, count: length))
            if let result = entry.match(query) { return result }
            step = sqlite3_step(statement)
        }
        guard step == SQLITE_DONE else { throw OfflineDictionaryError.invalidDatabase }
        return nil
    }
}
