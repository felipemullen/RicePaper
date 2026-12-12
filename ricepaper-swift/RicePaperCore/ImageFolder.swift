import Foundation
import ImageIO

struct LinkedImageFolder: Codable, Equatable {
    var url: URL
    var bookmark: Data
}

struct ImageFolderState: Codable, Equatable {
    var version = 1
    var folder: LinkedImageFolder?
    var currentFilename: String?
    var schedule: StreamSchedule?
}

struct ImageFolderStore {
    let url: URL
    func load() throws -> ImageFolderState {
        guard FileManager.default.fileExists(atPath: url.path) else { return ImageFolderState() }
        let value = try JSONDecoder().decode(ImageFolderState.self, from: Data(contentsOf: url))
        try value.schedule?.validate()
        guard value.version == 1, value.folder?.url.isFileURL ?? true else { throw ImageFolderError.invalidState }
        return value
    }
    func save(_ state: ImageFolderState) throws {
        try state.schedule?.validate()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(state).write(to: url, options: .atomic)
    }
}

enum ImageFolderError: LocalizedError {
    case invalidState, unavailable, empty, tooManyFiles
    var errorDescription: String? {
        switch self {
        case .invalidState: return "Image folder settings are invalid. The saved file has been left untouched."
        case .unavailable: return "Image folder access needs renewal. Choose Relink Folder."
        case .empty: return "The folder contains no readable JPEG, PNG, or TIFF images. Current wallpaper is retained."
        case .tooManyFiles: return "The folder exceeds the 10,000-entry limit. Current wallpaper is retained."
        }
    }
}

struct ImageFileStamp: Equatable {
    var size: Int
    var modified: Date?
    var identity: String? = nil
}

struct ImageFolderSnapshot {
    var images: [URL]
    var skipped: Int
    var cache: [URL: ImageFileStamp] = [:]
}

enum ImageFolderReader {
    static let extensions: Set<String> = ["jpg", "jpeg", "png", "tif", "tiff"]

    static func ordered(_ urls: [URL]) -> [URL] {
        urls.sorted {
            let a = $0.lastPathComponent, b = $1.lastPathComponent
            let result = a.compare(b, options: [.numeric, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            return result == .orderedSame ? a < b : result == .orderedAscending
        }
    }

    static func next(in images: [URL], currentFilename: String?) -> URL? {
        guard !images.isEmpty else { return nil }
        guard let index = images.firstIndex(where: { $0.lastPathComponent == currentFilename }) else { return images.first }
        return images[(index + 1) % images.count]
    }

    static func scan(_ directory: URL, previous: ImageFolderSnapshot? = nil) throws -> ImageFolderSnapshot {
        guard try directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw ImageFolderError.unavailable
        }
        var enumerationError: Error?
        guard let enumerator = FileManager.default.enumerator(at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey, .fileResourceIdentifierKey],
            options: [.skipsSubdirectoryDescendants, .skipsHiddenFiles],
            errorHandler: { _, error in enumerationError = error; return false }) else { throw ImageFolderError.unavailable }
        var images: [URL] = []
        var skipped = 0
        var cache: [URL: ImageFileStamp] = [:]
        var count = 0
        for case let url as URL in enumerator {
            count += 1
            guard count <= 10_000 else { throw ImageFolderError.tooManyFiles }
            guard extensions.contains(url.pathExtension.lowercased()) else { continue }
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey, .fileResourceIdentifierKey]),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  (values.fileSize ?? Int.max) <= 100 * 1024 * 1024 else { skipped += 1; continue }
            let stamp = ImageFileStamp(size: values.fileSize ?? 0, modified: values.contentModificationDate,
                identity: values.fileResourceIdentifier.map { String(describing: $0) })
            if previous?.cache[url] == stamp {
                images.append(url)
                cache[url] = stamp
                continue
            }
            guard isReadableImage(url) else {
                skipped += 1
                continue
            }
            images.append(url)
            cache[url] = stamp
        }
        if let enumerationError = enumerationError { throw enumerationError }
        return ImageFolderSnapshot(images: ordered(images), skipped: skipped, cache: cache)
    }

    // Decode only a tiny thumbnail, including when checking the selected image afresh.
    static func isReadableImage(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              values.isRegularFile == true, values.isSymbolicLink != true,
              (values.fileSize ?? Int.max) <= 100 * 1024 * 1024 else { return false }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0, width <= 100_000_000 / height,
                  CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceThumbnailMaxPixelSize: 1, kCGImageSourceShouldCache: false] as CFDictionary) != nil else { return false }
        return true
    }

    static func resolve(_ link: LinkedImageFolder) throws -> URL {
        var stale = false
        let url = try URL(resolvingBookmarkData: link.bookmark, options: [.withSecurityScope, .withoutUI],
                          relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale, url.standardizedFileURL == link.url else { throw ImageFolderError.unavailable }
        return url
    }

    static func read(_ link: LinkedImageFolder, previous: ImageFolderSnapshot? = nil) throws -> ImageFolderSnapshot {
        let url = try resolve(link)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try scan(url, previous: previous)
    }
}
