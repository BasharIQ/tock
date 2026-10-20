import Foundation
import Testing
@testable import Tock

private func localDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func sampleData() -> StoreData {
    let project = Project(name: "Client A", hourlyRate: 60)
    var finished = Task(name: "Design", projectID: project.id)
    let start = localDate(2026, 3, 7, 22, 30)
    finished.sessions = [Session(start: start, end: start.addingTimeInterval(5_400))]
    finished.finishedAt = start.addingTimeInterval(6_000)

    var running = Task(name: "Dev", projectID: project.id)
    running.sessions = [Session(start: start, end: start.addingTimeInterval(600))]

    return StoreData(projects: [project], tasks: [finished, running])
}

@Suite struct CSVTests {
    private func lines() -> [String] {
        CSVExporter.makeCSV(data: sampleData())
            .trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}"))
            .split(separator: "\n")
            .map(String.init)
    }

    @Test func header() {
        XCTAssertEqual(lines().first, "Project,Task,Started,Date Finished,Time Taken,Hours,Rate,Amount")
    }

    @Test func finishedTaskRow() {
        let row = lines().first { $0.contains("Design") }
        let columns = row!.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        #expect(columns[0] == "Client A")
        #expect(columns[2] == "2026-03-07 22:30")
        #expect(columns[3] == "2026-03-08")
        #expect(columns[4] == "1:30:00")
        #expect(columns[5] == "1.50")
        #expect(columns[6] == "60.00")
        #expect(columns[7] == "90.00")
    }

    @Test func unfinishedTaskHasEmptyFinishDate() {
        let row = lines().first { $0.contains("Dev") }
        let columns = row!.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        #expect(columns[3] == "")
        #expect(columns[4] == "0:10:00")
    }

    @Test func escaping() {
        #expect(CSVExporter.escape("plain") == "plain")
        #expect(CSVExporter.escape("a,b") == "\"a,b\"")
        #expect(CSVExporter.escape("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(CSVExporter.escape("line\nbreak") == "\"line\nbreak\"")
        #expect(CSVExporter.escape("line\rbreak") == "\"line\rbreak\"")
        #expect(CSVExporter.escape("line\r\nbreak") == "\"line\r\nbreak\"")
    }

    @Test func bomPrefix() {
        #expect(CSVExporter.makeCSV(data: sampleData()).hasPrefix("\u{FEFF}"))
    }

    @Test func amountIsBilledHoursTimesRate() {
        let project = Project(name: "P", hourlyRate: 100)
        var task = Task(name: "T", projectID: project.id)
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        task.sessions = [Session(start: start, end: start.addingTimeInterval(3_620))]
        let row = CSVExporter.makeCSV(data: StoreData(projects: [project], tasks: [task])).split(separator: "\n")[1]
        #expect(row.hasSuffix(",1:00:20,1.01,100.00,101.00"))
    }

    @Test func runningSessionIsExported() {
        let project = Project(name: "P", hourlyRate: 100)
        let task = Task(name: "T", projectID: project.id)
        let data = StoreData(projects: [project], tasks: [task], runningTaskID: task.id, runningStart: Date().addingTimeInterval(-7_200))
        let row = CSVExporter.makeCSV(data: data).split(separator: "\n")[1]
        #expect(row.hasSuffix(",2:00:00,2.00,100.00,200.00"))
    }

    @Test func startedIsEarliestSession() {
        let project = Project(name: "P", hourlyRate: 0)
        var task = Task(name: "T", projectID: project.id)
        let late = localDate(2026, 10, 2, 9, 0)
        let early = localDate(2026, 9, 30, 14, 5)
        task.sessions = [Session(start: late, end: late.addingTimeInterval(60)), Session(start: early, end: early.addingTimeInterval(60))]
        let row = CSVExporter.makeCSV(data: StoreData(projects: [project], tasks: [task])).split(separator: "\n")[1]
        #expect(row.split(separator: ",")[2] == "2026-09-30 14:05")
    }

    @Test func rowQuotesNamesWithCommasAndQuotes() {
        let project = Project(name: "Acme, Inc.", hourlyRate: 80)
        var task = Task(name: "Fix \"login\"", projectID: project.id)
        task.sessions = [Session(start: localDate(2026, 10, 1, 9, 0), end: localDate(2026, 10, 1, 9, 45))]
        task.finishedAt = localDate(2026, 10, 2, 12, 0)
        let csv = CSVExporter.makeCSV(data: StoreData(projects: [project], tasks: [task]))
        #expect(csv == "\u{FEFF}Project,Task,Started,Date Finished,Time Taken,Hours,Rate,Amount\n\"Acme, Inc.\",\"Fix \"\"login\"\"\",2026-10-01 09:00,2026-10-02,0:45:00,0.75,80.00,60.00\n")
    }
}

// Swift Testing has no XCTAssertEqual; keep parity with common expectations.
private func XCTAssertEqual<T: Equatable>(_ a: T, _ b: T) {
    #expect(a == b)
}
