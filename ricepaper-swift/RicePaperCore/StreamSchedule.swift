import Foundation

enum ScheduleUnit: String, Codable, CaseIterable, Identifiable {
    case minutes, hours, days
    var id: String { rawValue }
    var seconds: TimeInterval {
        switch self { case .minutes: return 60; case .hours: return 3600; case .days: return 86400 }
    }
    var title: String { rawValue.capitalized }
}

struct StreamSchedule: Codable, Equatable {
    var enabled = true
    var count = 1
    var unit = ScheduleUnit.days
    var nextDue: Date?
    var interval: TimeInterval { Double(count) * unit.seconds }

    func validate() throws {
        guard (1...999).contains(count), nextDue?.timeIntervalSince1970.isFinite ?? true else {
            throw StateFailure.invalidState
        }
    }

    func isDue(at now: Date) -> Bool {
        enabled && nextDue.map { $0 <= now } == true
    }

    mutating func reset(at now: Date) {
        nextDue = enabled ? now.addingTimeInterval(interval) : nil
    }
}

// A failed update keeps its durable due date, but cannot hammer the disk/provider every tick.
struct ScheduleRetryGate {
    private var retryAfter: Date?
    func allows(at now: Date) -> Bool { retryAfter.map { now >= $0 } ?? true }
    mutating func attempted(at now: Date) { retryAfter = now.addingTimeInterval(60) }
    mutating func clear() { retryAfter = nil }
}
