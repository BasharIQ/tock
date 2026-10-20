import Foundation
import Testing
@testable import Tock

private func makeStore() -> (Store, URL) {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("tock-test-\(UUID().uuidString).json")
    return (Store(fileURL: url), url)
}

extension Store {
    func isRunningTask(_ id: UUID) -> Bool {
        data.runningTaskID == id && isRunning
    }
}

@Suite struct ModelTests {
    @Test func sessionDuration() {
        let start = Date(timeIntervalSince1970: 0)
        let session = Session(start: start, end: start.addingTimeInterval(3661))
        #expect(abs(session.duration - 3661) < 0.001)
    }

    @Test func totalTimeAccumulatesAcrossSessions() {
        let start = Date(timeIntervalSince1970: 0)
        var task = Task(name: "T", projectID: UUID())
        task.sessions = [
            Session(start: start, end: start.addingTimeInterval(1800)),
            Session(start: start.addingTimeInterval(3600), end: start.addingTimeInterval(5400)),
        ]
        #expect(abs(task.totalTime - 3600) < 0.001)
    }

    @Test func startingTaskStopsRunningTask() {
        let (store, _) = makeStore()
        let project = store.data.projects[0]
        let a = store.addTask(name: "A", projectID: project.id)!
        let b = store.addTask(name: "B", projectID: project.id)!

        store.start(taskID: a.id, at: Date(timeIntervalSince1970: 1_000))
        store.start(taskID: b.id, at: Date(timeIntervalSince1970: 2_000))

        #expect(!store.isRunningTask(a.id))
        #expect(store.isRunningTask(b.id))
        let taskA = store.tasks(of: project.id).first { $0.id == a.id }
        #expect(taskA?.sessions.count == 1)
        #expect(abs((taskA?.sessions[0].duration ?? 0) - 1_000) < 0.001)
    }

    @Test func toggleStopsRunningTask() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        store.start(taskID: task.id)
        store.toggle(taskID: task.id)
        #expect(!store.isRunning)
        #expect(store.data.tasks[0].sessions.count == 1)
    }

    @Test func finishStampsTimeAndStops() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        let finishDate = Date(timeIntervalSince1970: 5_000)
        store.start(taskID: task.id, at: Date(timeIntervalSince1970: 4_000))
        store.finish(taskID: task.id, at: finishDate)

        #expect(!store.isRunning)
        #expect(store.data.tasks[0].finishedAt == finishDate)
        #expect(abs(store.data.tasks[0].sessions[0].duration - 1_000) < 0.001)
    }

    @Test func reopenClearsFinishedAt() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        store.finish(taskID: task.id)
        store.reopen(taskID: task.id)
        #expect(store.data.tasks[0].finishedAt == nil)
    }

    @Test func startingFinishedTaskReopensIt() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        store.finish(taskID: task.id)
        store.start(taskID: task.id)
        #expect(store.data.tasks[0].finishedAt == nil)
        #expect(store.isRunning)
    }

    @Test func lastWorkedTaskSkipsFinished() {
        let (store, _) = makeStore()
        let a = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        _ = store.addTask(name: "B", projectID: store.data.projects[0].id)
        store.start(taskID: a.id)
        store.finish(taskID: a.id)
        #expect(store.lastWorkedTask()?.name == "B")
    }

    @Test func earningsRounding() {
        let (store, _) = makeStore()
        let project = store.addProject(name: "P", hourlyRate: 33.33)
        let task = store.addTask(name: "T", projectID: project.id)!
        store.addSession(taskID: task.id, start: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 5_400))
        // 1.5h × 33.33 = 49.995 → 50.00
        let stored = store.data.tasks.first { $0.id == task.id }!
        #expect(abs(store.earnings(task: stored) - 50.0) < 0.0001)
    }

    @Test func moneyHasNoFloatArtifacts() {
        #expect(abs(Format.money(0.1 * 3) - 0.3) < 0.000001)
        #expect(Format.moneyString(123.456) == "123.46")
    }

    @Test func decimalHours() {
        #expect(abs(Format.decimalHours(5_400) - 1.5) < 0.0001)
        #expect(abs(Format.decimalHours(3_723) - 1.03) < 0.0001) // 1.0341… → 1.03
    }

    @Test(arguments: [
        ("", 0.0), ("75", 75), (" 80 ", 80), ("12.5", 12.5), ("12,5", 12.5), ("12,50", 12.5),
        ("1,500", 1_500), ("1.500", 1_500), ("1 500", 1_500), ("1'500", 1_500), ("1,50,000", 150_000),
        ("1,234.56", 1_234.56), ("1.234,56", 1_234.56),
    ])
    func parsesRateTyping(text: String, rate: Double) {
        #expect(Format.parseRate(text) == rate)
    }

    @Test(arguments: ["-5", "abc", "1e3", "inf", "nan", "1.2.3", "12,"])
    func rejectsInvalidRate(text: String) {
        #expect(Format.parseRate(text) == nil)
    }

    @Test func rateFieldShowsAndReadsBackTheRate() throws {
        let style = RateFormatStyle()
        #expect(style.format(1_500) == "1500")
        #expect(style.format(12.5) == "12.50")
        #expect(try style.parseStrategy.parse("12.50") == 12.5)
        #expect(try style.parseStrategy.parse("5,000") == 5_000)
        #expect(throws: CocoaError.self) { try style.parseStrategy.parse("-5") }
    }

    @Test func durationFormatting() {
        #expect(Format.duration(0) == "0:00:00")
        #expect(Format.duration(59) == "0:00:59")
        #expect(Format.duration(3_661) == "1:01:01")
        #expect(Format.duration(360_000) == "100:00:00")
    }

    @Test func runningSessionSurvivesReload() {
        let (store, url) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        let start = Date(timeIntervalSince1970: 1_000_000)
        store.start(taskID: task.id, at: start)

        let reloaded = Store(fileURL: url)
        #expect(reloaded.isRunning)
        #expect(reloaded.data.runningTaskID == task.id)
        #expect(abs(reloaded.runningElapsed(now: start.addingTimeInterval(120)) - 120) < 0.001)
    }

    @Test func deleteProjectRemovesTasksAndStopsRunning() {
        let (store, _) = makeStore()
        let project = store.addProject(name: "P", hourlyRate: 0)
        let task = store.addTask(name: "A", projectID: project.id)!
        store.start(taskID: task.id)
        store.deleteProject(id: project.id)
        #expect(store.data.tasks.isEmpty)
        #expect(!store.isRunning)
    }

    @Test func firstLaunchSeedsGeneralProject() {
        let (store, _) = makeStore()
        #expect(store.data.projects.first?.name == "General")
    }

    @Test func storeFileWithOnlyRequiredKeysLoads() throws {
        let (_, url) = makeStore()
        let projectID = UUID()
        try """
        {"projects":[{"id":"\(projectID)","name":"Client A"}],
         "tasks":[{"id":"\(UUID())","name":"Logo","projectID":"\(projectID)",
                   "sessions":[{"start":"2026-10-01T09:00:00Z","end":"2026-10-01T17:00:00Z"}]}]}
        """.write(to: url, atomically: true, encoding: .utf8)
        let store = Store(fileURL: url)
        #expect(store.data.projects.map(\.name) == ["Client A"])
        #expect(store.data.tasks.map(\.name) == ["Logo"])
        #expect(store.data.tasks.first?.totalTime == 28_800)
    }

    @Test func runningTaskMissingFromStoreFileIsNotLeftRunning() throws {
        let (_, url) = makeStore()
        let projectID = UUID()
        try """
        {"projects":[{"id":"\(projectID)","name":"P"}],"tasks":[],
         "runningTaskID":"\(UUID())","runningStart":"2026-10-01T09:00:00Z"}
        """.write(to: url, atomically: true, encoding: .utf8)
        let store = Store(fileURL: url)
        #expect(!store.isRunning)
        #expect(store.data.runningTaskID == nil)
    }

    @Test func unreadableStoreFileIsKeptAsBackup() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tock-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("store.json")
        try "{\"projects\": [".write(to: url, atomically: true, encoding: .utf8)
        let store = Store(fileURL: url)
        let backups = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent != "store.json" }
            .map { try String(contentsOf: $0, encoding: .utf8) }
        #expect(backups == ["{\"projects\": ["])
        #expect(store.data.projects.map(\.name) == ["General"])
    }

    @Test func runningSessionCountsTowardTotals() {
        let (store, _) = makeStore()
        let project = store.addProject(name: "P", hourlyRate: 100)
        let task = store.addTask(name: "T", projectID: project.id)!
        store.start(taskID: task.id, at: Date().addingTimeInterval(-7_200))
        #expect(store.totals(projectID: project.id).money == 200)
        #expect(store.grandTotals().money == 200)
    }

    @Test func updateSessionFixesForgottenStop() {
        let (store, url) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        let start = Date(timeIntervalSince1970: 0)
        store.addSession(taskID: task.id, start: start, end: start.addingTimeInterval(36_000))
        store.updateSession(taskID: task.id, index: 0, start: start, end: start.addingTimeInterval(3_600))
        #expect(Store(fileURL: url).data.tasks[0].totalTime == 3_600)
    }

    @Test func updateSessionClampsEndBeforeStart() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        let start = Date(timeIntervalSince1970: 10_000)
        store.addSession(taskID: task.id, start: start, end: start.addingTimeInterval(60))
        store.updateSession(taskID: task.id, index: 0, start: start, end: start.addingTimeInterval(-600))
        #expect(store.data.tasks[0].sessions[0].end == start)
    }

    @Test func overnightSessionCountsFullDuration() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        let start = ISO8601DateFormatter().date(from: "2026-10-01T22:00:00Z")!
        let end = ISO8601DateFormatter().date(from: "2026-10-02T02:30:00Z")!
        store.addSession(taskID: task.id, start: start, end: end)
        #expect(store.data.tasks[0].totalTime == 16_200)
    }

    @Test func deleteSessionRemovesOnlyThatSession() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        let start = Date(timeIntervalSince1970: 0)
        store.addSession(taskID: task.id, start: start, end: start.addingTimeInterval(60))
        store.addSession(taskID: task.id, start: start, end: start.addingTimeInterval(120))
        store.deleteSession(taskID: task.id, index: 0)
        #expect(store.data.tasks[0].sessions.map(\.duration) == [120])
    }

    @Test func sessionEditsIgnoreOutOfRangeIndex() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        let start = Date(timeIntervalSince1970: 0)
        store.addSession(taskID: task.id, start: start, end: start.addingTimeInterval(60))
        store.updateSession(taskID: task.id, index: 5, start: start, end: start.addingTimeInterval(999))
        store.deleteSession(taskID: task.id, index: 5)
        #expect(store.data.tasks[0].sessions.map(\.duration) == [60])
    }

    @Test func renamesAndRatePersist() {
        let (store, url) = makeStore()
        let project = store.addProject(name: "Old", hourlyRate: 50)
        let task = store.addTask(name: "Draft", projectID: project.id)!
        store.renameProject(id: project.id, name: "Client B")
        store.renameTask(id: task.id, name: "Final")
        store.setRate(projectID: project.id, rate: 75.5)
        let reloaded = Store(fileURL: url)
        #expect(reloaded.data.projects.last?.name == "Client B")
        #expect(reloaded.data.projects.last?.hourlyRate == 75.5)
        #expect(reloaded.data.tasks[0].name == "Final")
    }

    @Test func negativeRateIsClampedToZero() {
        let (store, _) = makeStore()
        let project = store.addProject(name: "P", hourlyRate: 50)
        store.setRate(projectID: project.id, rate: -10)
        #expect(store.data.projects.last?.hourlyRate == 0)
    }

    @Test func currencySymbolPersists() {
        let (store, url) = makeStore()
        store.setCurrencySymbol("€")
        #expect(Store(fileURL: url).data.currencySymbol == "€")
    }

    @Test func deletingRunningTaskStopsTimer() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        store.start(taskID: task.id)
        store.deleteTask(id: task.id)
        #expect(!store.isRunning)
        #expect(store.data.tasks.isEmpty)
    }

    @Test func startingTheRunningTaskKeepsItsElapsedTime() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        store.start(taskID: task.id, at: Date(timeIntervalSince1970: 1_000))
        store.start(taskID: task.id, at: Date(timeIntervalSince1970: 2_000))
        store.stop(at: Date(timeIntervalSince1970: 3_000))
        #expect(store.data.tasks[0].sessions.map(\.duration) == [2_000])
    }

    @Test func clearedCurrencySymbolStaysCleared() {
        let (store, url) = makeStore()
        store.setCurrencySymbol("")
        #expect(Store(fileURL: url).data.currencySymbol == "")
    }

    @Test func deletingAnotherProjectKeepsTimerRunning() {
        let (store, _) = makeStore()
        let keep = store.addProject(name: "Keep", hourlyRate: 0)
        let drop = store.addProject(name: "Drop", hourlyRate: 0)
        let task = store.addTask(name: "A", projectID: keep.id)!
        _ = store.addTask(name: "B", projectID: drop.id)
        store.start(taskID: task.id)
        store.deleteProject(id: drop.id)
        #expect(store.data.runningTaskID == task.id)
        #expect(store.data.tasks.map(\.name) == ["A"])
    }

    @Test func placeholderSessionEndsWhereTheRunningSessionStarts() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        store.start(taskID: task.id, at: Date(timeIntervalSince1970: 10_000))
        store.addPlaceholderSession(taskID: task.id, now: Date(timeIntervalSince1970: 11_200))
        #expect(store.data.tasks[0].sessions == [Session(start: Date(timeIntervalSince1970: 6_400), end: Date(timeIntervalSince1970: 10_000))])
    }

    @Test func placeholderSessionOnIdleTaskIsTheLastHour() {
        let (store, _) = makeStore()
        let task = store.addTask(name: "A", projectID: store.data.projects[0].id)!
        store.addPlaceholderSession(taskID: task.id, now: Date(timeIntervalSince1970: 11_200))
        #expect(store.data.tasks[0].sessions == [Session(start: Date(timeIntervalSince1970: 7_600), end: Date(timeIntervalSince1970: 11_200))])
    }

    @Test func saveFailureIsReportedAndClears() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tock-test-\(UUID().uuidString)")
        let store = Store(fileURL: dir.appendingPathComponent("store.json"))
        #expect(store.saveError != nil)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        store.setCurrencySymbol("€")
        #expect(store.saveError == nil)
    }
}
