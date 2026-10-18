import Foundation
import Testing
@testable import Tock

private func sampleData() -> StoreData {
    let project = Project(name: "Client A", hourlyRate: 60)
    var finished = Task(name: "Design", projectID: project.id)
    let start = Date(timeIntervalSince1970: 1_700_000_000)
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
        #expect(columns[3] == Format.date(Date(timeIntervalSince1970: 1_700_000_600))) // date finished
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
    }

    @Test func bomPrefix() {
        #expect(CSVExporter.makeCSV(data: sampleData()).hasPrefix("\u{FEFF}"))
    }
}

// Swift Testing has no XCTAssertEqual; keep parity with common expectations.
private func XCTAssertEqual<T: Equatable>(_ a: T, _ b: T) {
    #expect(a == b)
}
