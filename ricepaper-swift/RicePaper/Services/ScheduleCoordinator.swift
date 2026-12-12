import AppKit

@MainActor
final class ScheduleCoordinator {
    private let words: AppModel
    private let images: ImageFolderModel
    private let clock: () -> Date
    private var wordRetry = ScheduleRetryGate()
    private var imageRetry = ScheduleRetryGate()
    private var timer: Timer?
    private var ticking = false

    init(words: AppModel, images: ImageFolderModel, clock: @escaping () -> Date = Date.init) {
        self.words = words
        self.images = images
        self.clock = clock
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func tick() {
        guard !ticking else { return }
        ticking = true
        defer { ticking = false }
        let now = clock()
        if words.ready, words.currentWord != nil, words.schedule.isDue(at: now), wordRetry.allows(at: now) {
            wordRetry.attempted(at: now)
            if words.advanceWord(at: now, scheduled: true) { wordRetry.clear() }
        }
        if images.canScheduleAdvance, images.schedule.isDue(at: now), imageRetry.allows(at: now) {
            imageRetry.attempted(at: now)
            images.scheduledAdvance(at: now)
        }
    }
}
