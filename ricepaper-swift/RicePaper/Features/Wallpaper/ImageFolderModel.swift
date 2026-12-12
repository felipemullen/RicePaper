import AppKit
import Combine

@MainActor
final class ImageFolderModel: ObservableObject {
    @Published private(set) var state = ImageFolderState()
    @Published private(set) var images: [URL] = []
    @Published private(set) var enabled = false
    @Published private(set) var automaticPauseReason: String?
    @Published private(set) var busy = false
    @Published private(set) var error: String?
    @Published private(set) var folderStatus = "No image folder linked"
    private let wallpaper: WallpaperService
    private let store: ImageFolderStore
    private let clock: () -> Date
    private var operationTask: Task<Void, Never>?
    private var operationID = UUID()
    private var scheduleRevision = UUID()
    private var readOnly = false
    private var sessionFilename: String?
    private var scanTask: Task<Void, Never>?
    private var generation = UUID()
    private var lastSnapshot: ImageFolderSnapshot?
    var didChange: (() -> Void)?

    init(wallpaper: WallpaperService, clock: @escaping () -> Date = Date.init) {
        self.clock = clock
        self.wallpaper = wallpaper
        store = ImageFolderStore(url: RicePaperPaths.imageFolderState)
        do { state = try store.load() }
        catch { self.error = error.localizedDescription; readOnly = true }
        monitor()
    }

    var canEditSchedule: Bool { !readOnly }
    var canChoose: Bool { !readOnly && !busy && !enabled && !wallpaper.hasRecovery && !wallpaper.sessionActive }
    var canEnable: Bool { !readOnly && !busy && state.folder != nil && !images.isEmpty && wallpaper.canStart && !enabled }
    var canAdvance: Bool { !busy && enabled && wallpaper.sessionActive && wallpaper.hasRecovery && !images.isEmpty }
    var canScheduleAdvance: Bool { canAdvance && automaticPauseReason == nil }
    var schedulePauseReason: String? {
        if !enabled { return "Paused: folder wallpapers are off" }
        if let automaticPauseReason = automaticPauseReason { return automaticPauseReason }
        if !canAdvance && !busy { return "Paused: no available images or owned displays" }
        return nil
    }
    var canRestore: Bool { enabled || wallpaper.hasRecovery || wallpaper.sessionActive }
    var wallpaperStatus: String { wallpaper.status }

    func synchronize() {
        if !wallpaper.sessionActive { enabled = false }
        objectWillChange.send()
        didChange?()
    }

    private func save(_ value: ImageFolderState) throws {
        try store.save(value)
        state = value
    }

    func chooseFolder() {
        guard canChoose else { return }
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Link a folder of static JPEG, PNG, or TIFF wallpapers. Files stay in this folder; subfolders are not scanned."
        panel.directoryURL = state.folder?.url
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let scope = url.startAccessingSecurityScopedResource()
            defer { if scope { url.stopAccessingSecurityScopedResource() } }
            let data = try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                           includingResourceValuesForKeys: nil, relativeTo: nil)
            var value = state
            let sameFolder = value.folder?.url == url.standardizedFileURL
            value.folder = LinkedImageFolder(url: url.standardizedFileURL, bookmark: data)
            if !sameFolder { value.currentFilename = nil }
            try save(value)
            error = nil
            monitor()
        } catch { self.error = error.localizedDescription }
        didChange?()
    }

    func unlink() {
        guard canChoose else { return }
        do {
            try save(ImageFolderState())
            error = nil
            images = []
            folderStatus = "No image folder linked"
            monitor()
        } catch { self.error = error.localizedDescription }
        didChange?()
    }

    private func monitor() {
        scanTask?.cancel()
        generation = UUID()
        images = []
        lastSnapshot = nil
        guard let link = state.folder, !readOnly else { return }
        let id = generation
        folderStatus = "Checking image folder…"
        scanTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let owner = self else { return }
                let cache = owner.lastSnapshot
                let result = await Task.detached(priority: .utility) {
                    Result { try ImageFolderReader.read(link, previous: cache) }
                }.value
                guard !Task.isCancelled, let self = self, self.generation == id else { return }
                switch result {
                case .success(let snapshot):
                    self.lastSnapshot = snapshot
                    if self.images != snapshot.images { self.images = snapshot.images }
                    self.folderStatus = snapshot.images.isEmpty ? ImageFolderError.empty.localizedDescription :
                        "\(snapshot.images.count) images · \(snapshot.skipped) unreadable/unsupported image files skipped"
                case .failure(let failure):
                    self.lastSnapshot = nil
                    self.images = []
                    self.folderStatus = "\(failure.localizedDescription) Relink or restore access; current wallpaper is retained."
                }
                self.didChange?()
                // Discovery fallback for external edits, including edits while wallpapers are off.
                let interval: UInt64 = self.enabled ? 30_000_000_000 : 120_000_000_000
                do { try await Task.sleep(nanoseconds: interval) }
                catch { return }
            }
        }
    }

    var schedule: StreamSchedule { state.schedule ?? StreamSchedule() }

    func configureSchedule(enabled: Bool, count: Int, unit: ScheduleUnit) {
        guard !readOnly else { return }
        var schedule = StreamSchedule(enabled: enabled, count: count, unit: unit)
        schedule.reset(at: clock())
        var value = state
        value.schedule = schedule
        do {
            try save(value)
            scheduleRevision = UUID()
            automaticPauseReason = nil
            error = nil
        } catch { self.error = error.localizedDescription }
        didChange?()
    }

    func enable() { applyNext(starting: true) }
    func nextImage() { applyNext(starting: false) }
    func scheduledAdvance(at now: Date) {
        guard canScheduleAdvance, schedule.isDue(at: now) else { return }
        applyNext(starting: false, scheduled: true)
    }

    private func applyNext(starting: Bool, scheduled: Bool = false) {
        guard starting ? canEnable : canAdvance, let link = state.folder else { return }
        busy = true
        operationID = UUID()
        let id = operationID
        let revision = scheduleRevision
        didChange?()
        operationTask = Task { @MainActor in
            defer {
                if operationID == id { busy = false; didChange?() }
            }
            do {
                let cache = lastSnapshot
                let filename = starting ? state.currentFilename : (sessionFilename ?? state.currentFilename)
                let (snapshot, image) = try await Task.detached(priority: .userInitiated) {
                    let directory = try ImageFolderReader.resolve(link)
                    let scoped = directory.startAccessingSecurityScopedResource()
                    defer { if scoped { directory.stopAccessingSecurityScopedResource() } }
                    let snapshot = try ImageFolderReader.scan(directory, previous: cache)
                    guard let first = snapshot.images.first else { throw ImageFolderError.empty }
                    let image = starting
                        ? (snapshot.images.first(where: { $0.lastPathComponent == filename }) ?? first)
                        : (ImageFolderReader.next(in: snapshot.images, currentFilename: filename) ?? first)
                    guard ImageFolderReader.isReadableImage(image) else { throw ImageFolderError.empty }
                    return (snapshot, image)
                }.value
                guard !Task.isCancelled, operationID == id,
                      !scheduled || (scheduleRevision == revision && enabled && schedule.enabled) else { return }
                lastSnapshot = snapshot
                if images != snapshot.images { images = snapshot.images }
                let directory = try ImageFolderReader.resolve(link)
                let scope = directory.startAccessingSecurityScopedResource()
                defer { if scope { directory.stopAccessingSecurityScopedResource() } }
                let success = starting ? wallpaper.start(image: image) : wallpaper.advance(to: image, showErrors: !scheduled)
                guard success else {
                    if let message = wallpaper.lastError {
                        error = message
                        automaticPauseReason = "Automatic image changes are paused after an error. Retry Next Image or update the schedule to resume."
                    }
                    return
                }
                enabled = true
                sessionFilename = image.lastPathComponent
                var value = state
                value.currentFilename = image.lastPathComponent
                var schedule = value.schedule ?? StreamSchedule()
                schedule.reset(at: clock())
                value.schedule = schedule
                try save(value)
                automaticPauseReason = nil
                error = nil
            } catch {
                guard !Task.isCancelled, operationID == id else { return }
                self.error = error.localizedDescription
                automaticPauseReason = "Automatic image changes are paused after an error. Retry Next Image or update the schedule to resume."
            }
        }
    }

    func stop() {
        guard canRestore else { return }
        operationID = UUID()
        operationTask?.cancel()
        busy = false
        wallpaper.restore()
        enabled = false
        automaticPauseReason = nil
        didChange?()
    }
}
