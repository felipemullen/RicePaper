import AppKit
import CoreGraphics

// Optional static-image presentation; scheduling remains a separate coordinator.
@MainActor
final class WallpaperService {
    private let store: WallpaperJournalStore
    private var journal = WallpaperJournal()
    private var loadError: Error?
    private var timer: Timer?
    private var busy = false
    private(set) var sessionActive = false
    private(set) var pausedDisplays = Set<String>()
    var didChange: (() -> Void)?
    private(set) var lastError: String?
    private(set) var status = "Wallpaper changes are off"
    var hasRecovery: Bool { !journal.records.isEmpty }
    var canStart: Bool { loadError == nil && !hasRecovery }

    init() {
        store = WallpaperJournalStore(url: RicePaperPaths.wallpaperJournal)
        do {
            journal = try store.load()
            if hasRecovery { status = "Wallpaper recovery available" }
        } catch {
            loadError = error
            status = "Recovery journal could not be read"
        }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkForManualChanges() }
        }
    }

    private func displayID(_ screen: NSScreen) throws -> String {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else {
            throw failure("Cannot identify this display safely.")
        }
        return CFUUIDCreateString(nil, uuid) as String
    }

    private func failure(_ text: String) -> NSError {
        NSError(domain: "RicePaper.Wallpaper", code: 2, userInfo: [NSLocalizedDescriptionKey: text])
    }

    private func capture(_ screen: NSScreen) throws -> WallpaperState {
        guard let url = NSWorkspace.shared.desktopImageURL(for: screen), url.isFileURL,
              let raw = NSWorkspace.shared.desktopImageOptions(for: screen) else {
            throw failure("macOS did not expose a restorable desktop image and options.")
        }
        let supported: Set<NSWorkspace.DesktopImageOptionKey> = [.imageScaling, .allowClipping, .fillColor]
        guard Set(raw.keys).isSubset(of: supported) else {
            throw failure("This desktop exposes unsupported options; no wallpaper will be changed.")
        }
        var fill: [Double]?
        if let value = raw[.fillColor] {
            guard let color = (value as? NSColor)?.usingColorSpace(.sRGB) else {
                throw failure("Cannot preserve this desktop's fill color.")
            }
            fill = [Double(color.redComponent), Double(color.greenComponent),
                    Double(color.blueComponent), Double(color.alphaComponent)]
        }
        return WallpaperState(url: url.standardizedFileURL, options: WallpaperOptions(
            scaling: (raw[.imageScaling] as? NSNumber)?.intValue,
            clipping: (raw[.allowClipping] as? NSNumber)?.boolValue, fill: fill))
    }

    private func options(_ value: WallpaperOptions) -> [NSWorkspace.DesktopImageOptionKey: Any] {
        var result: [NSWorkspace.DesktopImageOptionKey: Any] = [:]
        if let scaling = value.scaling { result[.imageScaling] = scaling }
        if let clipping = value.clipping { result[.allowClipping] = clipping }
        if let fill = value.fill, fill.count == 4 {
            result[.fillColor] = NSColor(srgbRed: fill[0], green: fill[1], blue: fill[2], alpha: fill[3])
        }
        return result
    }

    private func bookmark(_ url: URL) throws -> Data {
        try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                             includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    private func resolve(_ data: Data, expected: URL) throws -> URL {
        var stale = false
        let url = try URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI],
                          relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale, url.standardizedFileURL == expected else {
            throw failure("A wallpaper file bookmark is stale or has moved. Recovery remains saved.")
        }
        return url
    }

    private func authorizeOriginal(_ url: URL) throws -> Data {
        // Some system wallpapers are readable without a user-granted scope.
        if let data = try? bookmark(url), NSImage(contentsOf: url) != nil { return data }
        let panel = NSOpenPanel()
        panel.message = "Allow Rice Paper to preserve this original wallpaper for restoration: \(url.lastPathComponent)"
        panel.directoryURL = url.deletingLastPathComponent()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let selected = panel.url,
              selected.standardizedFileURL == url else {
            throw failure("Original wallpaper access was not granted. No test was started.")
        }
        return try bookmark(selected)
    }

    @discardableResult func start(image suppliedImage: URL? = nil) -> Bool {
        guard !busy else { return false }
        busy = true
        lastError = nil
        defer { busy = false; didChange?() }
        NSApp.activate(ignoringOtherApps: true)
        do {
            if let loadError = loadError { throw loadError }
            guard !hasRecovery else { throw failure("Restore the previous test before starting another.") }
            let confirmation = NSAlert()
            confirmation.messageText = "Enable static wallpapers on connected displays?"
            confirmation.informativeText = "Continue only if every display and Space uses a static image. This spike cannot safely identify or restore dynamic/video wallpapers or inactive Spaces. The original URL and image options will be saved before each change. Manual wallpaper changes end ownership for that display."
            confirmation.addButton(withTitle: suppliedImage == nil ? "Choose Test Image…" : "Enable Folder Wallpapers")
            confirmation.addButton(withTitle: "Cancel")
            guard confirmation.runModal() == .alertFirstButtonReturn else { return false }
            let image: URL
            if let suppliedImage = suppliedImage {
                image = suppliedImage
            } else {
                let panel = NSOpenPanel()
                panel.allowedFileTypes = ["jpg", "jpeg", "png", "tif", "tiff"]
                panel.message = "Choose one static image for the optional wallpaper test."
                guard panel.runModal() == .OK, let selected = panel.url else { return false }
                image = selected
            }
            let scoped = image.startAccessingSecurityScopedResource()
            defer { if scoped { image.stopAccessingSecurityScopedResource() } }
            guard NSImage(contentsOf: image) != nil else { throw failure("The selected image cannot be decoded.") }
            let imageBookmark = try bookmark(image)
            // Preflight every display before making any change.
            let plans = try NSScreen.screens.map { screen -> (NSScreen, WallpaperRecord) in
                let original = try capture(screen)
                guard ["jpg", "jpeg", "png", "tif", "tiff"].contains(original.url.pathExtension.lowercased()) else {
                    throw failure("Only static JPEG, PNG, and TIFF originals are supported by this spike.")
                }
                return (screen, WallpaperRecord(displayID: try displayID(screen), original: original,
                    originalBookmark: try authorizeOriginal(original.url),
                    applied: WallpaperState(url: image.standardizedFileURL, options: original.options),
                    appliedBookmark: imageBookmark))
            }
            for (screen, record) in plans {
                // Recheck after panels: a user/system change during preflight must not be overwritten.
                guard try capture(screen) == record.original else {
                    throw failure("The desktop changed while preparing the test. No further changes were applied.")
                }
                var updated = journal
                updated.records.append(record)
                try commit(updated) // Durable intent BEFORE mutation, including the crash window.
                try NSWorkspace.shared.setDesktopImageURL(image, for: screen, options: options(record.applied.options))
                let actual = try capture(screen)
                guard actual == record.applied else {
                    throw failure("macOS reported an unexpected desktop state. Inspect the desktop before recovery.")
                }
            }
            sessionActive = true
            pausedDisplays.removeAll()
            status = "Static wallpaper session active"
            didChange?()
            return true
        } catch {
            lastError = error.localizedDescription
            status = hasRecovery ? "Wallpaper changes need recovery" : "Wallpaper changes were not started"
            didChange?()
            show(error)
            return false
        }
    }

    private func commit(_ value: WallpaperJournal) throws {
        try store.save(value)
        journal = value
    }

    func checkForManualChanges() {
        guard !busy, loadError == nil, hasRecovery else { return }
        do {
            var updated = journal
            for screen in NSScreen.screens {
                let id = try displayID(screen)
                guard let record = updated.records.first(where: { $0.displayID == id }) else { continue }
                let current = try capture(screen)
                if !record.owns(current) {
                    updated.records.removeAll { $0.displayID == id }
                    pausedDisplays.insert(id)
                    status = "Wallpaper changed externally; preserving your choice"
                }
            }
            if updated != journal { try commit(updated); didChange?() }
        } catch {
            status = "Wallpaper state check failed; recovery retained"
            didChange?()
        }
    }

    // Return false if disconnected displays, inaccessible files, or write failures need later recovery.
    @discardableResult func restore(showErrors: Bool = true) -> Bool {
        guard !busy else { return false }
        busy = true
        sessionActive = false
        defer { busy = false; didChange?() }
        do {
            if let loadError = loadError { throw loadError }
            for screen in NSScreen.screens {
                let id = try displayID(screen)
                guard let record = journal.records.first(where: { $0.displayID == id }) else { continue }
                let current = try capture(screen)
                if record.owns(current) {
                    let url = try resolve(record.originalBookmark, expected: record.original.url)
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    guard NSImage(contentsOf: url) != nil else {
                        throw failure("The original wallpaper is not readable. Recovery remains saved.")
                    }
                    // Check ownership again immediately before applying restoration.
                    guard try capture(screen) == current else { continue }
                    try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: options(record.original.options))
                    guard try capture(screen) == record.original else {
                        throw failure("macOS did not confirm the original wallpaper. Recovery remains saved.")
                    }
                }
                var updated = journal
                updated.records.removeAll { $0.displayID == id }
                try commit(updated)
            }
            status = hasRecovery ? "Recovery waiting for disconnected displays" : "Wallpaper changes are off"
            didChange?()
            return !hasRecovery
        } catch {
            status = "Wallpaper restoration incomplete; recovery saved"
            didChange?()
            if showErrors { show(error) }
            return false
        }
    }

    // Keep the first original across every advance. Never adopt a generated/rotated image as original.
    @discardableResult func advance(to image: URL, showErrors: Bool = true) -> Bool {
        guard !busy, sessionActive, loadError == nil else { return false }
        checkForManualChanges()
        busy = true
        lastError = nil
        defer { busy = false; didChange?() }
        do {
            guard NSImage(contentsOf: image) != nil else { throw failure("The next image is unreadable. Current wallpaper was retained.") }
            let imageBookmark = try bookmark(image)
            var changed = false
            var owned = false
            for screen in NSScreen.screens {
                let id = try displayID(screen)
                guard let record = journal.records.first(where: { $0.displayID == id }) else { continue }
                let current = try capture(screen)
                guard record.owns(current) else {
                    var updated = journal
                    updated.records.removeAll { $0.displayID == id }
                    try commit(updated)
                    pausedDisplays.insert(id)
                    continue
                }
                owned = true
                if current.url == image.standardizedFileURL { continue }
                let target = WallpaperState(url: image.standardizedFileURL, options: record.applied.options)
                let next = record.advancing(to: target, bookmark: imageBookmark, current: current)
                var updated = journal
                updated.records[updated.records.firstIndex(where: { $0.displayID == id })!] = next
                try commit(updated) // Both old and next ownership states recover if interrupted here.
                try NSWorkspace.shared.setDesktopImageURL(image, for: screen, options: options(target.options))
                guard try capture(screen) == target else { throw failure("macOS did not confirm the next wallpaper. Recovery remains saved.") }
                updated = journal
                if let index = updated.records.firstIndex(where: { $0.displayID == id }) {
                    updated.records[index].previousApplied = nil
                }
                try commit(updated)
                changed = true
            }
            status = journal.records.isEmpty ? "All displays paused; preserving manual choices" : "Folder wallpapers active"
            if !pausedDisplays.isEmpty { status += " · \(pausedDisplays.count) display(s) paused" }
            return changed || owned
        } catch {
            lastError = error.localizedDescription
            status = "Image advance failed; recovery retained"
            if showErrors { show(error) }
            return false
        }
    }

    private func show(_ error: Error) {
        let alert = NSAlert(error: error)
        alert.runModal()
    }
}
