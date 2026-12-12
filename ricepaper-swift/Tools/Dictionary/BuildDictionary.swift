import Foundation

@main
struct BuildDictionary {
    static func main() {
        do { try build() }
        catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }
    private static func build() throws {
        guard CommandLine.arguments.count == 3 else {
            FileHandle.standardError.write(Data("Usage: build-dictionary SOURCE_XML NEW_DATABASE\n".utf8))
            exit(2)
        }
        var reported = -1
        let info = try JMdictConverter.build(source: URL(fileURLWithPath: CommandLine.arguments[1]),
            destination: URL(fileURLWithPath: CommandLine.arguments[2])) { progress in
            let bucket = Int(progress * 10)
            if bucket > reported { reported = bucket; print("Indexing \(bucket * 10)%") }
        }
        print("Built \(info.entries) entries; \(info.bytes) bytes; snapshot \(info.version)")
        let db = URL(fileURLWithPath: CommandLine.arguments[2])
        for term in ["言葉", "量子力学", "ことば", "not-a-japanese-word"] {
            let result = try OfflineDictionary.lookup(term, at: db)
            print("\(term): \(result?.reading ?? "no match")")
        }
    }
}
