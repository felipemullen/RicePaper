import Foundation

struct WallpaperOptions: Codable, Equatable {
    var scaling: Int?
    var clipping: Bool?
    var fill: [Double]?
}

struct WallpaperState: Codable, Equatable {
    var url: URL
    var options: WallpaperOptions
}

struct WallpaperRecord: Codable, Equatable {
    var displayID: String
    var original: WallpaperState
    var originalBookmark: Data
    var applied: WallpaperState
    var appliedBookmark: Data
    var previousApplied: WallpaperState?

    // A later user selection (including changed image options) relinquishes ownership.
    func owns(_ current: WallpaperState) -> Bool { current == applied || current == previousApplied }

    func advancing(to state: WallpaperState, bookmark: Data, current: WallpaperState? = nil) -> WallpaperRecord {
        var next = self
        next.previousApplied = current ?? applied
        next.applied = state
        next.appliedBookmark = bookmark
        return next
    }
}

struct WallpaperJournal: Codable, Equatable {
    var version = 1
    var records: [WallpaperRecord] = []
}

struct WallpaperJournalStore {
    let url: URL

    func load() throws -> WallpaperJournal {
        guard FileManager.default.fileExists(atPath: url.path) else { return WallpaperJournal() }
        let journal = try JSONDecoder().decode(WallpaperJournal.self, from: Data(contentsOf: url))
        guard journal.version == 1 else {
            throw NSError(domain: "RicePaper.Wallpaper", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Unsupported wallpaper recovery journal. It has been left untouched."])
        }
        return journal
    }

    func save(_ journal: WallpaperJournal) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(journal).write(to: url, options: .atomic)
    }
}
