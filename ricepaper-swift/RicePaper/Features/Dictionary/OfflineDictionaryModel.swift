import AppKit
import Combine
import Darwin

@MainActor
final class OfflineDictionaryModel: ObservableObject {
    @Published private(set) var installed: OfflineDictionaryInfo?
    @Published private(set) var hasFile = false
    @Published private(set) var busy = true
    @Published private(set) var phase = "Checking offline dictionary…"
    @Published private(set) var progress: Double?
    @Published private(set) var error: String?
    private var task: Task<Void, Never>?
    private var cancellation: DictionaryCancellation?
    private var operation = UUID()
    var didChange: (() -> Void)?

    init() {
        task = Task { @MainActor in
            defer { busy = false }
            do {
                let info = try await Task.detached(priority: .utility) {
                    try FileManager.default.createDirectory(at: OfflineDictionaryConfiguration.directory, withIntermediateDirectories: true)
                    // Only abandoned staging data is removed; installed data is never treated as cache.
                    let staging = OfflineDictionaryConfiguration.directory.appendingPathComponent("staging")
                    if FileManager.default.fileExists(atPath: staging.path) { try FileManager.default.removeItem(at: staging) }
                    return try OfflineDictionary.info(at: OfflineDictionaryConfiguration.installedURL, fullValidation: true)
                }.value
                installed = info
                hasFile = info != nil
                phase = info == nil ? "Not installed" : "Installed"
            } catch {
                hasFile = FileManager.default.fileExists(atPath: OfflineDictionaryConfiguration.installedURL.path)
                self.error = error.localizedDescription
                phase = "Offline dictionary needs attention"
            }
        }
    }

    var canCancel: Bool { busy && cancellation != nil }

    func download() {
        guard !busy else { return }
        busy = true
        error = nil
        progress = 0
        phase = "Preparing download…"
        operation = UUID()
        let id = operation
        let token = DictionaryCancellation()
        cancellation = token
        let staging = OfflineDictionaryConfiguration.directory.appendingPathComponent("staging/" + id.uuidString)
        task = Task { @MainActor in
            defer { busy = false; progress = nil; cancellation = nil }
            do {
                try await Task.detached(priority: .utility) {
                    try token.check()
                    try OfflineDictionaryStorage.prepare(staging)
                }.value
                try Task.checkCancellation()
                phase = "Downloading dictionary…"
                let source = staging.appendingPathComponent("JMdict.xml")
                try await OfflineDictionaryDownload.fetch(to: source) { fraction in
                    Task { @MainActor [weak self] in
                        guard let self = self, self.operation == id, self.phase == "Downloading dictionary…" else { return }
                        self.progress = fraction
                    }
                }
                try Task.checkCancellation()
                phase = "Building offline index…"
                progress = 0
                let database = staging.appendingPathComponent("dictionary.sqlite")
                let info = try await Task.detached(priority: .utility) {
                    try JMdictConverter.build(source: source, destination: database, cancellation: token) { fraction in
                        Task { @MainActor [weak self] in
                            guard let self = self, self.operation == id, self.phase == "Building offline index…" else { return }
                            self.progress = fraction
                        }
                    }
                }.value
                try Task.checkCancellation()
                try token.check()
                phase = "Installing dictionary…"
                // Both files are on the same volume. Readers holding the previous inode can finish safely.
                try OfflineDictionaryStorage.install(database, at: OfflineDictionaryConfiguration.installedURL,
                    cancellation: token, validate: { _ in }) // Full validation completed by the converter above.
                installed = info
                hasFile = true
                phase = "Installed"
                didChange?()
            } catch {
                if Task.isCancelled || error is CancellationError {
                    phase = installed == nil ? "Download cancelled" : "Installed · replacement cancelled"
                } else {
                    self.error = error.localizedDescription
                    phase = installed == nil ? "Download failed — retry when ready" : "Installed · replacement failed"
                }
            }
            // Cleanup is serialized before enabling a new operation; it never removes the installed path.
            await Task.detached(priority: .utility) { try? FileManager.default.removeItem(at: staging) }.value
        }
    }

    func cancel() {
        guard busy, cancellation != nil else { return }
        cancellation?.cancel()
        task?.cancel()
        phase = "Cancelling…"
    }

    func remove() {
        guard !busy, hasFile else { return }
        busy = true
        task = Task { @MainActor in
            defer { busy = false }
            do {
                try await Task.detached(priority: .utility) {
                    try OfflineDictionaryStorage.remove(OfflineDictionaryConfiguration.installedURL)
                }.value
                installed = nil
                hasFile = false
                error = nil
                phase = "Not installed"
                didChange?()
            } catch { self.error = error.localizedDescription }
        }
    }
}
