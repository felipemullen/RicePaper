import Foundation
import Darwin

enum OfflineDictionaryStorage {
    static func prepare(_ directory: URL, availableBytes: Int64? = nil) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let attributes = try FileManager.default.attributesOfFileSystem(forPath: directory.path)
        let available = availableBytes ?? (attributes[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        guard available >= OfflineDictionaryConfiguration.minimumFreeBytes else {
            throw OfflineDictionaryError.insufficientSpace
        }
    }

    static func install(_ staged: URL, at installed: URL, cancellation: DictionaryCancellation,
                        validate: (URL) throws -> Void = { url in
                            guard try OfflineDictionary.info(at: url, fullValidation: true) != nil else {
                                throw OfflineDictionaryError.invalidDatabase
                            }
                        }) throws {
        try cancellation.check()
        try validate(staged)
        try cancellation.check()
        guard rename(staged.path, installed.path) == 0 else { throw OfflineDictionaryError.databaseWrite }
    }

    static func remove(_ installed: URL) throws {
        if FileManager.default.fileExists(atPath: installed.path) { try FileManager.default.removeItem(at: installed) }
    }
}
