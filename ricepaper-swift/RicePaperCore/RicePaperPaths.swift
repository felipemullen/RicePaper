import Foundation

// First-release storage layout. No legacy import or compatibility paths.
enum RicePaperPaths {
    static var applicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RicePaper", isDirectory: true)
    }
    static var caches: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RicePaper", isDirectory: true)
    }
    static var settings: URL { applicationSupport.appendingPathComponent("settings-v1.json") }
    static var imageFolderState: URL { applicationSupport.appendingPathComponent("image-folder-v1.json") }
    static var wallpaperJournal: URL { applicationSupport.appendingPathComponent("wallpaper-journal.json") }
    static var dictionaryCache: URL { caches.appendingPathComponent("dictionary-cache-v1.json") }
    static var offlineDictionaryDirectory: URL { applicationSupport.appendingPathComponent("OfflineDictionary", isDirectory: true) }
}
