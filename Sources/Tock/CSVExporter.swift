import AppKit
import UniformTypeIdentifiers

enum CSVExporter {
    static func export(store: Store) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType.commaSeparatedText]
        panel.canCreateDirectories = true
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyyMMdd-HHmm"
        panel.nameFieldStringValue = "tock-\(stamp.string(from: Date())).csv"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try makeCSV(data: store.data).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    /// Columns: Project, Task, Started, Date Finished, Time Taken, Hours, Rate, Amount.
    /// "Date Finished" is when Finish was clicked; empty for unfinished tasks.
    /// A BOM is prepended so Excel opens the file as UTF-8.
    static func makeCSV(data: StoreData) -> String {
        var lines = ["Project,Task,Started,Date Finished,Time Taken,Hours,Rate,Amount"]
        let projects = Dictionary(uniqueKeysWithValues: data.projects.map { ($0.id, $0) })
        let tasks = data.tasks.sorted {
            let lp = projects[$0.projectID]?.name ?? ""
            let rp = projects[$1.projectID]?.name ?? ""
            if lp != rp { return lp < rp }
            return $0.createdAt < $1.createdAt
        }
        for task in tasks {
            let project = projects[task.projectID]
            let rate = project?.hourlyRate ?? 0
            lines.append([
                escape(project?.name ?? ""),
                escape(task.name),
                task.sessions.first.map { Format.dateTime($0.start) } ?? "",
                task.finishedAt.map(Format.date) ?? "",
                Format.duration(task.totalTime),
                String(format: "%.2f", Format.decimalHours(task.totalTime)),
                String(format: "%.2f", rate),
                String(format: "%.2f", Format.money(task.totalTime / 3600 * rate)),
            ].joined(separator: ","))
        }
        return "\u{FEFF}" + lines.joined(separator: "\n") + "\n"
    }

    static func escape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }
}
