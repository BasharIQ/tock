import Foundation

struct Session: Codable, Hashable {
    var start: Date
    var end: Date

    var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

struct Project: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var hourlyRate: Double = 0
}

struct Task: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var projectID: UUID
    var sessions: [Session] = []
    var finishedAt: Date? = nil
    var createdAt: Date = Date()

    var totalTime: TimeInterval { sessions.reduce(0) { $0 + $1.duration } }
    var lastActivity: Date? { sessions.map(\.end).max() }
    var isFinished: Bool { finishedAt != nil }
}

struct StoreData: Codable {
    var projects: [Project] = []
    var tasks: [Task] = []
    var runningTaskID: UUID? = nil
    var runningStart: Date? = nil
}

// MARK: - Pure formatting / math helpers (unit-tested)

enum Format {
    static func duration(_ interval: TimeInterval) -> String {
        let t = Int(max(0, interval.rounded()))
        return String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
    }

    /// Rounds to 2 decimals to avoid float artifacts in money values.
    static func money(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    static func moneyString(_ value: Double) -> String {
        String(format: "%.2f", money(value))
    }

    static func decimalHours(_ interval: TimeInterval) -> Double {
        money(interval / 3600)
    }

    static func date(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func dateTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }
}
