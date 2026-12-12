import AppKit
import Combine

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var state = AppState()
    @Published private(set) var lists: [BundledWordList] = []
    @Published private(set) var loading = true
    @Published private(set) var readOnly = false
    @Published var error: String?
    @Published private(set) var linking = false
    @Published private(set) var linkStatus: String?
    @Published private(set) var draftText: TextPreferences?
    @Published private(set) var savingText = false
    private var textSaveTask: Task<Void, Never>?
    var effectiveText: TextPreferences { draftText ?? state.text }
    private var monitoringTask: Task<Void, Never>?
    private var linkGeneration = UUID()
    @Published private(set) var lookupStatus = "Waiting for vocabulary…"
    @Published private(set) var onlineEntry: VocabularyEntry?
    private var lookupTask: Task<Void, Never>?
    private var lookupID = UUID()
    private var lookupWord: String?
    private var lookupNetwork: Bool?
    private let repository: VocabularyRepository
    private var entries: [String: VocabularyEntry] = [:]
    private let store: AppStateStore
    private let clock: () -> Date
    var didChange: (() -> Void)?

    init(clock: @escaping () -> Date = Date.init) {
        self.clock = clock
        repository = VocabularyRepository(cacheURL: RicePaperPaths.dictionaryCache)
        store = AppStateStore(url: RicePaperPaths.settings)
        do { state = try store.load() }
        catch { self.error = error.localizedDescription; readOnly = true }
        let contentURL = Bundle.main.url(forResource: "content", withExtension: "json")
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { () throws -> BundledContent in
                guard let url = contentURL else { throw StateFailure.invalidContent }
                let content = try JSONDecoder().decode(BundledContent.self, from: Data(contentsOf: url))
                try content.validate()
                return content
            }
            DispatchQueue.main.async { self.finishLoading(result) }
        }
    }

    private func finishLoading(_ result: Result<BundledContent, Error>) {
        switch result {
        case .success(let content):
            lists = content.lists.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            entries = Dictionary(uniqueKeysWithValues: content.vocabulary.map { ($0.word, $0) })
            loading = false
            if !availableLists.contains(where: { $0.id == state.selectedList }) {
                readOnly = true
                error = "The saved word list is unavailable. Saved settings have been left untouched."
            } else if !readOnly {
                update { value in
                    if value.wordSchedule == nil {
                        var initial = StreamSchedule()
                        initial.reset(at: clock())
                        value.wordSchedule = initial
                    }
                    if let first = WordSelection.current(words: words, excluded: Set(value.excluded),
                                                          saved: value.progress[value.selectedList]) {
                        value.progress[value.selectedList] = first
                    }
                }
            }
        case .failure(let failure):
            loading = false
            readOnly = true
            error = failure.localizedDescription
        }
        if !readOnly { startMonitoring() }
        refreshLookup()
        didChange?()
    }

    var availableLists: [BundledWordList] {
        guard let custom = state.customList else { return lists }
        return lists + [BundledWordList(id: LinkedWordList.listID,
            name: "Custom · " + custom.url.lastPathComponent, words: custom.words)]
    }

    var words: [String] { availableLists.first { $0.id == state.selectedList }?.words ?? [] }
    var currentWord: String? {
        WordSelection.current(words: words, excluded: Set(state.excluded), saved: state.progress[state.selectedList])
    }
    var entry: VocabularyEntry? {
        currentWord.map { entries[$0] ?? (onlineEntry?.word == $0 ? onlineEntry : nil) ?? .raw($0) }
    }
    var applicationPreferences: ApplicationPreferences { state.applicationPreferences ?? ApplicationPreferences() }
    var onlineLookupEnabled: Bool { state.onlineLookupEnabled ?? true }
    var ready: Bool { !loading && !readOnly && !savingText }

    // Save first, publish second. A failed write never advances the visible word or preferences.
    @discardableResult func update(_ mutation: (inout AppState) -> Void) -> Bool {
        guard ready else { return false }
        var next = state
        next.text = effectiveText
        mutation(&next)
        do {
            try store.save(next)
            state = next
            draftText = nil
            textSaveTask?.cancel()
            error = nil
            refreshLookup()
            didChange?()
            return true
        } catch {
            self.error = "Unable to save changes: \(error.localizedDescription)"
            return false
        }
    }

    // Keep dragging responsive; persist one settled value on a background executor.
    func setTextScale(_ path: WritableKeyPath<TextPreferences, Double>, value: Double) {
        guard ready else { return }
        var text = effectiveText
        text[keyPath: path] = value
        draftText = text
        didChange?()
        textSaveTask?.cancel()
        textSaveTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 250_000_000) }
            catch { return }
            self?.commitTextDraft()
        }
    }

    private func commitTextDraft() {
        guard ready, let text = draftText else { return }
        var next = state
        next.text = text
        let snapshot = next
        let store = store
        savingText = true
        Task { @MainActor in
            defer { savingText = false }
            do {
                try await Task.detached(priority: .userInitiated) { try store.save(snapshot) }.value
                state = snapshot
                error = nil
            } catch {
                self.error = "Unable to save changes: \(error.localizedDescription)"
            }
            draftText = nil
            didChange?()
        }
    }

    // Do not terminate during a write; flush any debounce still waiting to run.
    func prepareToTerminate() -> Bool {
        guard !savingText else { return false }
        if draftText != nil { return update { _ in } }
        return true
    }

    func selectList(_ id: String) {
        guard let list = availableLists.first(where: { $0.id == id }) else { return }
        update { value in
            value.selectedList = id
            var schedule = value.wordSchedule ?? StreamSchedule()
            schedule.reset(at: clock())
            value.wordSchedule = schedule
            value.progress[id] = WordSelection.current(words: list.words, excluded: Set(value.excluded),
                                                       saved: value.progress[id])
        }
    }

    var schedule: StreamSchedule { state.wordSchedule ?? StreamSchedule() }

    func configureSchedule(enabled: Bool, count: Int, unit: ScheduleUnit) {
        var schedule = StreamSchedule(enabled: enabled, count: count, unit: unit)
        schedule.reset(at: clock())
        update { $0.wordSchedule = schedule }
    }

    func nextWord() { _ = advanceWord(at: clock(), scheduled: false) }

    @discardableResult func advanceWord(at now: Date, scheduled: Bool) -> Bool {
        guard ready, currentWord != nil, !scheduled || schedule.isDue(at: now) else { return false }
        let next = WordSelection.next(words: words, excluded: Set(state.excluded),
                                      current: currentWord, random: state.randomOrder)
        return update {
            $0.progress[$0.selectedList] = next
            var schedule = $0.wordSchedule ?? StreamSchedule()
            schedule.reset(at: now)
            $0.wordSchedule = schedule
        }
    }

    func excludeCurrent() {
        guard let word = currentWord else { return }
        excludeWord(word)
    }

    @discardableResult func excludeWord(_ input: String) -> Bool {
        let word = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty, !state.excluded.contains(word) else { return false }
        let excluded = Set(state.excluded).union([word])
        let next = word == currentWord
            ? WordSelection.next(words: words, excluded: excluded, current: word, random: state.randomOrder)
            : currentWord
        return update {
            $0.excluded = excluded.sorted()
            $0.progress[$0.selectedList] = next
        }
    }

    func restore(_ word: String) { update { $0.excluded.removeAll { $0 == word } } }

    func chooseCustomList() {
        guard ready && !linking else { return }
        NSApp.activate(ignoringOtherApps: true)
        do {
            guard let chosen = try LinkedListAccess.choose(previous: state.customList) else { return }
            linking = true
            Task { @MainActor in
                defer { linking = false }
                do {
                    let first = try await Task.detached(priority: .utility) { try LinkedListAccess.read(chosen) }.value
                    try await Task.sleep(nanoseconds: 750_000_000)
                    let second = try await Task.detached(priority: .utility) { try LinkedListAccess.read(chosen) }.value
                    guard first == second else {
                        linkStatus = "The file is still changing. Try linking again after saving."
                        return
                    }
                    var link = chosen
                    link.words = second
                    let samePath = state.customList?.url == link.url
                    if update({ value in
                        value.customList = link
                        value.selectedList = LinkedWordList.listID
                        var schedule = value.wordSchedule ?? StreamSchedule()
                        schedule.reset(at: clock())
                        value.wordSchedule = schedule
                        value.progress[LinkedWordList.listID] = WordSelection.current(words: second,
                            excluded: Set(value.excluded), saved: samePath ? value.progress[LinkedWordList.listID] : nil)
                    }) {
                        linkStatus = "Linked file is up to date."
                        startMonitoring()
                    }
                } catch {
                    linkStatus = "Could not link file: \(error.localizedDescription)"
                }
            }
        } catch { linkStatus = error.localizedDescription }
    }

    func unlinkCustomList() {
        guard !linking else { return }
        if update({ value in
            value.customList = nil
            value.progress.removeValue(forKey: LinkedWordList.listID)
            if value.selectedList == LinkedWordList.listID { value.selectedList = "MostFrequent1000" }
        }) {
            monitoringTask?.cancel()
            linkGeneration = UUID()
            linkStatus = nil
        }
    }

    private func startMonitoring() {
        monitoringTask?.cancel()
        linkGeneration = UUID()
        guard let link = state.customList else { return }
        let generation = linkGeneration
        monitoringTask = Task { @MainActor [weak self] in
            var stabilizer = WordListStabilizer()
            var stableStamp: LinkedListAccess.Stamp?
            while !Task.isCancelled {
                let stamp = stableStamp
                let read = await Task.detached(priority: .utility) {
                    Result { try LinkedListAccess.readIfChanged(link, since: stamp) }
                }.value
                guard !Task.isCancelled, let self = self, self.linkGeneration == generation else { return }
                if case .success((_, nil)) = read {
                    do { try await Task.sleep(nanoseconds: 1_000_000_000) }
                    catch { return }
                    continue
                }
                let result = read.map { $0.1 ?? [] }
                if case .failure = read { stableStamp = nil }
                switch result {
                case .failure(let error):
                    self.linkStatus = "\(error.localizedDescription) Last valid words remain available. Use Relink File if access needs renewal."
                case .success(let words):
                    if words != self.state.customList?.words { self.linkStatus = "Waiting for file edits to settle…" }
                }
                if let words = stabilizer.observe(result) {
                    if words != self.state.customList?.words {
                        let saved = self.state.progress[LinkedWordList.listID]
                        if self.update({ value in
                            value.customList?.words = words
                            value.progress[LinkedWordList.listID] = WordSelection.current(words: words,
                                excluded: Set(value.excluded), saved: saved)
                        }) {
                            self.linkStatus = "Linked file is up to date."
                            if case .success(let value) = read { stableStamp = value.0 }
                        }
                    } else {
                        self.linkStatus = "Linked file is up to date."
                        if case .success(let value) = read { stableStamp = value.0 }
                    }
                }
                do { try await Task.sleep(nanoseconds: 1_000_000_000) }
                catch { return }
            }
        }
    }


    func setOnlineLookup(_ enabled: Bool) { update { $0.onlineLookupEnabled = enabled } }
    func retryLookup() { refreshLookup(force: true, bypassCache: true) }
    func offlineDictionaryChanged() { refreshLookup(force: true) }

    private func refreshLookup(force: Bool = false, bypassCache: Bool = false) {
        guard !loading else { return }
        let word = currentWord
        let network = onlineLookupEnabled
        guard force || lookupWord != word || lookupNetwork != network else { return }
        lookupTask?.cancel()
        lookupID = UUID()
        let id = lookupID
        lookupWord = word
        lookupNetwork = network
        onlineEntry = nil
        guard let word = word else { lookupStatus = "No eligible word to look up."; return }
        if entries[word] != nil { lookupStatus = "Bundled definition"; return }
        lookupStatus = network ? "Looking up definition…" : "Checking cached definitions…"
        let repository = repository
        lookupTask = Task { @MainActor [weak self] in
            do {
                let result = try await repository.lookup(word, allowNetwork: network, bypassCache: bypassCache)
                guard !Task.isCancelled, let self = self, self.lookupID == id, self.currentWord == word else { return }
                self.onlineEntry = result.entry
                if result.offline {
                    self.lookupStatus = result.entry == nil ? "No offline match; showing original word. No online request was made." : "Installed offline JMdict definition"
                } else if result.entry == nil {
                    self.lookupStatus = "No exact match; showing the original word."
                } else {
                    self.lookupStatus = result.cached ? "Cached JMdict definition (via Jisho)" : "JMdict definition via Jisho"
                }
                if result.cacheWarning { self.lookupStatus += " · could not save cache" }
                self.didChange?()
            } catch {
                guard !Task.isCancelled, let self = self, self.lookupID == id, self.currentWord == word else { return }
                self.lookupStatus = "\(error.localizedDescription) The original word remains visible."
                self.didChange?()
            }
        }
    }

    func recoverSettings() {
        guard readOnly, !loading, !lists.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = "Reset unreadable settings?"
        alert.informativeText = "Rice Paper will save a backup and reset vocabulary preferences, text controls, exclusions, word progress, and the linked word file. Wallpaper settings/recovery and offline downloads are kept. System login items will not be changed."
        alert.addButton(withTitle: "Back Up & Reset")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            if FileManager.default.fileExists(atPath: store.url.path) {
                let backup = store.url.deletingLastPathComponent().appendingPathComponent("settings-backup-" + UUID().uuidString + ".json")
                try FileManager.default.copyItem(at: store.url, to: backup)
            }
            var reset = AppState()
            let previous = state.applicationPreferences ?? ApplicationPreferences()
            reset.applicationPreferences = ApplicationPreferences(showDockIcon: false,
                wantsLaunchAtLogin: previous.wantsLaunchAtLogin, loginRegistrationAttempted: true)
            var schedule = StreamSchedule()
            schedule.reset(at: clock())
            reset.wordSchedule = schedule
            reset.progress[reset.selectedList] = lists.first(where: { $0.id == reset.selectedList })?.words.first
            try store.save(reset)
            monitoringTask?.cancel()
            linkGeneration = UUID()
            linkStatus = nil
            lookupTask?.cancel()
            lookupWord = nil
            state = reset
            readOnly = false
            error = nil
            refreshLookup(force: true)
            didChange?()
        } catch { self.error = "Settings could not be reset: \(error.localizedDescription)" }
    }

    func clearDictionaryCache() {
        lookupTask?.cancel()
        lookupID = UUID()
        let id = lookupID
        lookupWord = currentWord
        onlineEntry = nil
        lookupStatus = "Clearing dictionary cache…"
        didChange?()
        Task { @MainActor in
            do {
                try await repository.clearCache()
                guard lookupID == id else { return }
                if FileManager.default.fileExists(atPath: OfflineDictionaryConfiguration.installedURL.path) {
                    refreshLookup(force: true)
                } else {
                    lookupStatus = "Cache cleared. Next word or Retry Lookup can fetch definitions again."
                }
            } catch {
                guard lookupID == id else { return }
                lookupStatus = "Could not clear dictionary cache: \(error.localizedDescription)"
            }
            didChange?()
        }
    }

}
