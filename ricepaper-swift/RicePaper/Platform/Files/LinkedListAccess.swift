import AppKit

// No UI or shared mutable state: reading happens outside the main actor.
enum LinkedListAccess {
    static func read(_ link: LinkedWordList) throws -> [String] {
        var stale = false
        let directory = try URL(resolvingBookmarkData: link.directoryBookmark,
            options: [.withSecurityScope, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale, directory.standardizedFileURL == link.url.deletingLastPathComponent().standardizedFileURL else {
            throw WordListFileError.needsRelink
        }
        let accessing = directory.startAccessingSecurityScopedResource()
        defer { if accessing { directory.stopAccessingSecurityScopedResource() } }
        // Read by linked path, not the old inode bookmark: atomic replacements keep their link.
        return try WordListParser.read(link.url)
    }

    @MainActor static func choose(previous: LinkedWordList?) throws -> LinkedWordList? {
        let panel = NSOpenPanel()
        panel.title = previous == nil ? "Link Custom Word List" : "Relink Custom Word List"
        panel.message = "Choose a UTF-8 text file with one word per line. Edits to this file will update Rice Paper."
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if let previous = previous { panel.directoryURL = previous.url.deletingLastPathComponent() }
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let fileScope = url.startAccessingSecurityScopedResource()
        defer { if fileScope { url.stopAccessingSecurityScopedResource() } }
        let fileBookmark = try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                              includingResourceValuesForKeys: nil, relativeTo: nil)
        let folder = NSOpenPanel()
        folder.title = "Allow Linked File Updates"
        folder.message = "Select \(url.deletingLastPathComponent().lastPathComponent) to allow read-only access after your editor replaces the file while saving. Rice Paper will read only the linked file."
        folder.directoryURL = url.deletingLastPathComponent()
        folder.canChooseFiles = false
        folder.canChooseDirectories = true
        folder.allowsMultipleSelection = false
        guard folder.runModal() == .OK, let directory = folder.url else { return nil }
        guard directory.standardizedFileURL == url.deletingLastPathComponent().standardizedFileURL else {
            throw WordListFileError.needsRelink
        }
        let directoryScope = directory.startAccessingSecurityScopedResource()
        defer { if directoryScope { directory.stopAccessingSecurityScopedResource() } }
        let directoryBookmark = try directory.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                                          includingResourceValuesForKeys: nil, relativeTo: nil)
        // Validation is done off the UI thread after panels close, before anything is committed.
        return LinkedWordList(url: url.standardizedFileURL, fileBookmark: fileBookmark,
                              directoryBookmark: directoryBookmark, words: [])
    }
}
