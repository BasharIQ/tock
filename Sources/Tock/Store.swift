import Combine
import Foundation

/// Single source of truth. All mutations go through here and end in a save +
/// a change notification that the menu, overlay, and Manage window observe.
final class Store: ObservableObject {
    static let changedNotification = Notification.Name("TockStoreChanged")
    static let saveFailedNotification = Notification.Name("TockStoreSaveFailed")

    static let shared = Store()

    private let fileURL: URL
    private(set) var data: StoreData
    private(set) var backupURL: URL?
    private(set) var saveError: Error?

    init(fileURL: URL? = nil) {
        let dir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Tock", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = fileURL ?? dir.appendingPathComponent("store.json")
        data = StoreData()
        if FileManager.default.fileExists(atPath: self.fileURL.path) {
            do {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                data = try decoder.decode(StoreData.self, from: Data(contentsOf: self.fileURL))
                if let id = data.runningTaskID, !data.tasks.contains(where: { $0.id == id }) {
                    data.runningTaskID = nil
                    data.runningStart = nil
                }
            } catch {
                NSLog("Tock: failed to load store: \(error)")
                moveUnreadableFileAside()
            }
        }
        if data.projects.isEmpty {
            data.projects = [Project(name: "General")]
            save()
        }
    }

    // MARK: - Running / stopping

    var isRunning: Bool { data.runningTaskID != nil && data.runningStart != nil }

    func runningTask() -> Task? {
        guard let id = data.runningTaskID else { return nil }
        return data.tasks.first { $0.id == id }
    }

    /// Elapsed time of the running session only.
    func runningElapsed(now: Date = Date()) -> TimeInterval {
        guard let start = data.runningStart else { return 0 }
        return max(0, now.timeIntervalSince(start))
    }

    /// Total elapsed for the running task including prior sessions.
    func runningTaskElapsed(now: Date = Date()) -> TimeInterval {
        guard let task = runningTask() else { return 0 }
        return time(of: task, now: now)
    }

    /// Live earnings for the running task at its project's rate.
    func runningEarnings(now: Date = Date()) -> Double {
        guard let task = runningTask() else { return 0 }
        return earnings(task: task, now: now)
    }

    @discardableResult
    func stop(at date: Date = Date()) -> Task? {
        guard let id = data.runningTaskID, let start = data.runningStart,
              let index = data.tasks.firstIndex(where: { $0.id == id }) else { return nil }
        let end = max(start, date)
        data.tasks[index].sessions.append(Session(start: start, end: end))
        data.runningTaskID = nil
        data.runningStart = nil
        save()
        return data.tasks[index]
    }

    /// Starts a task, stopping any other running task first. Reopens finished tasks.
    func start(taskID: UUID, at date: Date = Date()) {
        guard !(isRunning && data.runningTaskID == taskID) else { return }
        if isRunning { stop(at: date) }
        guard let index = data.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        data.tasks[index].finishedAt = nil
        data.runningTaskID = taskID
        data.runningStart = date
        save()
    }

    /// Starts the given task if idle, stops it if it is the running one.
    func toggle(taskID: UUID, at date: Date = Date()) {
        if data.runningTaskID == taskID {
            stop(at: date)
        } else {
            start(taskID: taskID, at: date)
        }
    }

    /// Stops (if running) and marks the task finished at the given moment.
    func finish(taskID: UUID, at date: Date = Date()) {
        if data.runningTaskID == taskID { stop(at: date) }
        guard let index = data.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        data.tasks[index].finishedAt = date
        save()
    }

    func reopen(taskID: UUID) {
        guard let index = data.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        data.tasks[index].finishedAt = nil
        save()
    }

    /// Most recently active unfinished task, for quick resume.
    func lastWorkedTask() -> Task? {
        data.tasks
            .filter { !$0.isFinished }
            .sorted { ($0.lastActivity ?? $0.createdAt) > ($1.lastActivity ?? $1.createdAt) }
            .first
    }

    // MARK: - Projects & tasks CRUD

    @discardableResult
    func addProject(name: String, hourlyRate: Double) -> Project {
        let project = Project(name: name, hourlyRate: hourlyRate)
        data.projects.append(project)
        save()
        return project
    }

    func renameProject(id: UUID, name: String) {
        guard let i = data.projects.firstIndex(where: { $0.id == id }) else { return }
        data.projects[i].name = name
        save()
    }

    func setRate(projectID: UUID, rate: Double) {
        guard let i = data.projects.firstIndex(where: { $0.id == projectID }) else { return }
        data.projects[i].hourlyRate = max(0, rate)
        save()
    }

    @discardableResult
    func addTask(name: String, projectID: UUID) -> Task? {
        guard data.projects.contains(where: { $0.id == projectID }) else { return nil }
        let task = Task(name: name, projectID: projectID)
        data.tasks.append(task)
        save()
        return task
    }

    func renameTask(id: UUID, name: String) {
        guard let i = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        data.tasks[i].name = name
        save()
    }

    func deleteTask(id: UUID) {
        if data.runningTaskID == id { data.runningTaskID = nil; data.runningStart = nil }
        data.tasks.removeAll { $0.id == id }
        save()
    }

    func deleteProject(id: UUID) {
        data.projects.removeAll { $0.id == id }
        if let runningID = data.runningTaskID,
           data.tasks.first(where: { $0.id == runningID })?.projectID == id {
            data.runningTaskID = nil
            data.runningStart = nil
        }
        data.tasks.removeAll { $0.projectID == id }
        save()
    }

    // MARK: - Sessions

    func addSession(taskID: UUID, start: Date, end: Date) {
        guard let i = data.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        data.tasks[i].sessions.append(Session(start: start, end: max(start, end)))
        save()
    }

    func addPlaceholderSession(taskID: UUID, now: Date = Date()) {
        let end = data.runningTaskID == taskID ? min(now, data.runningStart ?? now) : now
        addSession(taskID: taskID, start: end.addingTimeInterval(-3_600), end: end)
    }

    func updateSession(taskID: UUID, index: Int, start: Date, end: Date) {
        guard let i = data.tasks.firstIndex(where: { $0.id == taskID }),
              data.tasks[i].sessions.indices.contains(index) else { return }
        let end = max(start, end)
        data.tasks[i].sessions[index] = Session(start: start, end: end)
        save()
    }

    func deleteSession(taskID: UUID, index: Int) {
        guard let i = data.tasks.firstIndex(where: { $0.id == taskID }),
              data.tasks[i].sessions.indices.contains(index) else { return }
        data.tasks[i].sessions.remove(at: index)
        save()
    }

    // MARK: - Aggregates

    func tasks(of projectID: UUID) -> [Task] {
        data.tasks.filter { $0.projectID == projectID }
    }

    func project(of task: Task) -> Project? {
        data.projects.first { $0.id == task.projectID }
    }

    func time(of task: Task, now: Date = Date()) -> TimeInterval {
        data.time(of: task, now: now)
    }

    func earnings(task: Task, now: Date = Date()) -> Double {
        guard let project = project(of: task) else { return 0 }
        return Format.amount(time(of: task, now: now), rate: project.hourlyRate)
    }

    func totals(projectID: UUID, now: Date = Date()) -> (time: TimeInterval, money: Double) {
        let tasks = tasks(of: projectID)
        let time = tasks.reduce(0) { $0 + self.time(of: $1, now: now) }
        let money = tasks.reduce(0) { $0 + earnings(task: $1, now: now) }
        return (time, Format.money(money))
    }

    func grandTotals(now: Date = Date()) -> (time: TimeInterval, money: Double) {
        let all = data.projects.map { totals(projectID: $0.id, now: now) }
        return (all.reduce(0) { $0 + $1.time }, Format.money(all.reduce(0) { $0 + $1.money }))
    }

    func setCurrencySymbol(_ symbol: String) {
        data.currencySymbol = symbol
        save()
    }

    // MARK: - Persistence

    private func moveUnreadableFileAside() {
        let backup = fileURL.deletingPathExtension()
            .appendingPathExtension("unreadable-\(Format.posix("yyyyMMdd-HHmmss").string(from: Date())).json")
        do {
            try FileManager.default.moveItem(at: fileURL, to: backup)
            backupURL = backup
        } catch {
            NSLog("Tock: failed to back up unreadable store: \(error)")
        }
    }

    private func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let payload = try encoder.encode(data)
            try payload.write(to: fileURL, options: .atomic)
            saveError = nil
        } catch {
            NSLog("Tock: failed to save store: \(error)")
            if saveError == nil {
                saveError = error
                NotificationCenter.default.post(name: Self.saveFailedNotification, object: nil)
            }
        }
        objectWillChange.send()
        NotificationCenter.default.post(name: Self.changedNotification, object: nil)
    }
}
