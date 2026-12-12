import Foundation
import SQLite3

final class DictionaryCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func cancel() { lock.lock(); value = true; lock.unlock() }
    func check() throws {
        lock.lock(); let cancelled = value; lock.unlock()
        if cancelled { throw CancellationError() }
    }
}

// Streaming parser; one entry is retained at a time. Internal DTD entities may expand,
// but external resources are never resolved. Only English glosses are indexed.
final class JMdictConverter: NSObject, XMLParserDelegate {
    private let database: DictionarySQLite
    private var entryStatement: OpaquePointer!
    private var termStatement: OpaquePointer!
    private let cancellation: DictionaryCancellation
    private let progress: (Double) -> Void
    private var entry = JMdictEntry()
    private var writing: JMdictEntry.Writing?
    private var reading: JMdictEntry.Reading?
    private var sense: JMdictEntry.Sense?
    private var text = ""
    private var english = true
    private var count = 0
    private var failure: Error?
    private var rootSeen = false
    private let encoder = JSONEncoder()

    private init(database: DictionarySQLite, cancellation: DictionaryCancellation, progress: @escaping (Double) -> Void) throws {
        self.database = database
        self.cancellation = cancellation
        self.progress = progress
        super.init()
        encoder.outputFormatting = [.sortedKeys]
        entryStatement = try database.prepare("INSERT INTO entries(id,payload) VALUES(?,?)")
        termStatement = try database.prepare("INSERT OR IGNORE INTO terms(term,entryID,kind,common) VALUES(?,?,?,?)")
    }
    deinit {
        if let entryStatement = entryStatement { sqlite3_finalize(entryStatement) }
        if let termStatement = termStatement { sqlite3_finalize(termStatement) }
    }

    static func build(source: URL, destination: URL, cancellation: DictionaryCancellation = DictionaryCancellation(),
                      maximumDatabasePages: Int = 65_536,
                      progress: @escaping (Double) -> Void = { _ in }) throws -> OfflineDictionaryInfo {
        try cancellation.check()
        guard (1...65_536).contains(maximumDatabasePages) else { throw OfflineDictionaryError.databaseWrite }
        let size = (try FileManager.default.attributesOfItem(atPath: source.path)[.size] as? NSNumber)?.int64Value
        guard size == OfflineDictionaryConfiguration.sourceBytes else { throw OfflineDictionaryError.invalidSource }
        let headerFile = try FileHandle(forReadingFrom: source)
        let prefix = try headerFile.read(upToCount: 64 * 1024) ?? Data()
        try headerFile.close()
        guard String(decoding: prefix, as: UTF8.self).contains("JMdict created: " + OfflineDictionaryConfiguration.snapshot) else {
            throw OfflineDictionaryError.invalidSource
        }
        guard !FileManager.default.fileExists(atPath: destination.path) else { throw OfflineDictionaryError.databaseWrite }
        var complete = false
        defer { if !complete { try? FileManager.default.removeItem(at: destination) } }
        let db = try DictionarySQLite(destination, writable: true)
        try db.execute("PRAGMA journal_mode=DELETE; PRAGMA synchronous=FULL; PRAGMA max_page_count=\(maximumDatabasePages); PRAGMA user_version=1; CREATE TABLE metadata(key TEXT PRIMARY KEY,value TEXT NOT NULL); CREATE TABLE entries(id INTEGER PRIMARY KEY,payload BLOB NOT NULL); CREATE TABLE terms(term TEXT NOT NULL,entryID INTEGER NOT NULL,kind INTEGER NOT NULL,common INTEGER NOT NULL,PRIMARY KEY(term,entryID,kind)) WITHOUT ROWID; BEGIN IMMEDIATE;")
        let converter = try JMdictConverter(database: db, cancellation: cancellation, progress: progress)
        guard let stream = InputStream(url: source) else { throw OfflineDictionaryError.invalidSource }
        let parser = XMLParser(stream: stream)
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = converter
        let parsed = parser.parse()
        if let failure = converter.failure { throw failure }
        try cancellation.check()
        guard parsed, converter.count == OfflineDictionaryConfiguration.entryCount else { throw OfflineDictionaryError.invalidSource }
        try db.execute("INSERT INTO metadata VALUES('snapshot','\(OfflineDictionaryConfiguration.snapshot)'),('sourceBytes','\(OfflineDictionaryConfiguration.sourceBytes)'),('entries','\(OfflineDictionaryConfiguration.entryCount)'),('attribution','JMdict: Electronic Dictionary Research and Development Group'),('license','CC BY-SA 4.0'),('licenseURL','https://www.edrdg.org/edrdg/newlic.html'),('conversion','Rice Paper streaming English-gloss index; preserves writing/reading/sense restrictions; no examples'); CREATE INDEX term_lookup ON terms(term,kind,common DESC,entryID); COMMIT; VACUUM;")
        try cancellation.check()
        guard let info = try OfflineDictionary.info(at: destination, fullValidation: true) else { throw OfflineDictionaryError.invalidDatabase }
        complete = true
        progress(1)
        return info
    }

    private func common(_ value: String) -> Bool { ["news1", "ichi1", "spec1", "gai1"].contains(value) }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        text = ""
        if !rootSeen {
            rootSeen = true
            guard elementName == "JMdict" else { failure = OfflineDictionaryError.invalidSource; parser.abortParsing(); return }
        }
        switch elementName {
        case "entry": entry = JMdictEntry()
        case "k_ele": writing = JMdictEntry.Writing()
        case "r_ele": reading = JMdictEntry.Reading()
        case "sense": sense = JMdictEntry.Sense()
        case "re_nokanji": reading?.noKanji = true
        case "gloss": english = attributes["xml:lang"] == nil || attributes["xml:lang"] == "eng"
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
        if text.utf8.count > 1024 * 1024 { failure = OfflineDictionaryError.invalidSource; parser.abortParsing() }
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName {
        case "ent_seq": entry.id = Int64(value) ?? 0
        case "keb": writing?.text = value
        case "ke_pri": if common(value) { writing?.common = true }
        case "k_ele": if let writing = writing { entry.writings.append(writing) }; writing = nil
        case "reb": reading?.text = value
        case "re_pri": if common(value) { reading?.common = true }
        case "re_restr": reading?.restrictions.append(value)
        case "r_ele": if let reading = reading { entry.readings.append(reading) }; reading = nil
        case "stagk": sense?.writings.append(value)
        case "stagr": sense?.readings.append(value)
        case "gloss": if english { sense?.glosses.append(value) }
        case "sense": if let sense = sense { entry.senses.append(sense) }; sense = nil
        case "entry":
            do {
                try cancellation.check()
                guard entry.id > 0, !entry.readings.isEmpty, entry.readings.allSatisfy({ !$0.text.isEmpty }),
                      entry.writings.allSatisfy({ !$0.text.isEmpty }), entry.senses.contains(where: { !$0.glosses.isEmpty }) else {
                    throw OfflineDictionaryError.invalidSource
                }
                try insertEntry()
                count += 1
                if count % 1000 == 0 { progress(min(0.99, Double(count) / Double(OfflineDictionaryConfiguration.entryCount))) }
            } catch { failure = error; parser.abortParsing() }
        default: break
        }
        text = ""
    }
    func parser(_ parser: XMLParser, resolveExternalEntityName name: String, systemID: String?) -> Data? { nil }
    func parser(_ parser: XMLParser, foundExternalEntityDeclarationWithName name: String, publicID: String?, systemID: String?) {
        failure = OfflineDictionaryError.invalidSource
        parser.abortParsing()
    }

    private func insertEntry() throws {
        let data = try encoder.encode(entry)
        sqlite3_reset(entryStatement); sqlite3_clear_bindings(entryStatement)
        sqlite3_bind_int64(entryStatement, 1, entry.id)
        _ = data.withUnsafeBytes { sqlite3_bind_blob(entryStatement, 2, $0.baseAddress, Int32(data.count), DictionarySQLite.transient) }
        guard sqlite3_step(entryStatement) == SQLITE_DONE else { throw OfflineDictionaryError.databaseWrite }
        for (text, kind, common) in entry.writings.map({ ($0.text, 0, $0.common) }) + entry.readings.map({ ($0.text, 1, $0.common) }) {
            sqlite3_reset(termStatement); sqlite3_clear_bindings(termStatement)
            sqlite3_bind_text(termStatement, 1, text, -1, DictionarySQLite.transient)
            sqlite3_bind_int64(termStatement, 2, entry.id)
            sqlite3_bind_int(termStatement, 3, Int32(kind))
            sqlite3_bind_int(termStatement, 4, common ? 1 : 0)
            guard sqlite3_step(termStatement) == SQLITE_DONE else { throw OfflineDictionaryError.databaseWrite }
        }
    }
}
