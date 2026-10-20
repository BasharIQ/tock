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
    var currencySymbol: String = "$"

    func sessions(of task: Task, now: Date = Date()) -> [Session] {
        guard task.id == runningTaskID, let start = runningStart else { return task.sessions }
        return task.sessions + [Session(start: start, end: max(start, now))]
    }

    func time(of task: Task, now: Date = Date()) -> TimeInterval {
        sessions(of: task, now: now).reduce(0) { $0 + $1.duration }
    }
}

extension Project {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        hourlyRate = try c.decodeIfPresent(Double.self, forKey: .hourlyRate) ?? 0
    }
}

extension Task {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        projectID = try c.decode(UUID.self, forKey: .projectID)
        sessions = try c.decodeIfPresent([Session].self, forKey: .sessions) ?? []
        finishedAt = try c.decodeIfPresent(Date.self, forKey: .finishedAt)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? sessions.map(\.start).min() ?? Date()
    }
}

extension StoreData {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        projects = try c.decodeIfPresent([Project].self, forKey: .projects) ?? []
        tasks = try c.decodeIfPresent([Task].self, forKey: .tasks) ?? []
        runningTaskID = try c.decodeIfPresent(UUID.self, forKey: .runningTaskID)
        runningStart = try c.decodeIfPresent(Date.self, forKey: .runningStart)
        currencySymbol = try c.decodeIfPresent(String.self, forKey: .currencySymbol) ?? "$"
    }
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

    static func amount(_ interval: TimeInterval, rate: Double) -> Double {
        money(decimalHours(interval) * rate)
    }

    static func parseRate(_ text: String) -> Double? {
        let text = text.filter { !" \u{00A0}\u{202F}'’".contains($0) }
        if text.isEmpty { return 0 }
        let isSeparator: (Character) -> Bool = { $0 == "." || $0 == "," }
        let isDigits: (Substring) -> Bool = { $0.allSatisfy { $0.isASCII && $0.isNumber } }
        guard let last = text.lastIndex(where: isSeparator) else {
            return isDigits(text[...]) ? Double(text) : nil
        }
        let fraction = text[text.index(after: last)...]
        if fraction.count == 3 {
            let whole = text.filter { !isSeparator($0) }[...]
            return isDigits(whole) ? Double(whole) : nil
        }
        guard !fraction.isEmpty, isDigits(fraction), !text[..<last].contains(text[last]) else { return nil }
        let whole = text[..<last].filter { !isSeparator($0) }[...]
        return isDigits(whole) ? Double("0\(whole).\(fraction)") : nil
    }

    static func date(_ date: Date) -> String {
        posix("yyyy-MM-dd").string(from: date)
    }

    static func dateTime(_ date: Date) -> String {
        posix("yyyy-MM-dd HH:mm").string(from: date)
    }

    static func posix(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }
}
