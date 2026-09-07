import AppKit

/// Rebuilds the status bar menu every time it opens so times, earnings, and
/// running state are always fresh.
final class MenuBuilder: NSObject, NSMenuDelegate {
    weak var target: AppDelegate?
    private let store = Store.shared

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        build(into: menu)
    }

    private func item(_ title: String, _ action: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = target
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func build(into menu: NSMenu) {
        // Running / quick resume
        if let task = store.runningTask() {
            menu.addItem(disabled("\(task.name) — \(Format.duration(store.runningTaskElapsed())) · $\(Format.moneyString(store.runningEarnings()))"))
            menu.addItem(item("Stop", #selector(AppDelegate.stopRunning(_:))))
            menu.addItem(item("Finish", #selector(AppDelegate.finishRunning(_:))))
        } else if let last = store.lastWorkedTask() {
            let resume = item("Resume “\(last.name)”", #selector(AppDelegate.resumeLast(_:)))
            resume.representedObject = last.id.uuidString
            menu.addItem(resume)
        }
        menu.addItem(.separator())

        // Active tasks per project
        for project in store.data.projects {
            let totals = store.totals(projectID: project.id)
            menu.addItem(disabled("\(project.name) — \(Format.duration(totals.time)) · $\(Format.moneyString(totals.money))"))
            let tasks = store.tasks(of: project.id).filter { !$0.isFinished }
            if tasks.isEmpty {
                menu.addItem(disabled("    No tasks yet"))
            }
            for task in tasks {
                let isRunning = store.data.runningTaskID == task.id
                let row = item("\(isRunning ? "⏸ " : "▶ ")\(task.name) — \(Format.duration(task.totalTime)) · $\(Format.moneyString(store.earnings(task: task)))",
                               #selector(AppDelegate.startStopTask(_:)))
                row.representedObject = task.id.uuidString
                menu.addItem(row)
            }
            menu.addItem(.separator())
        }

        // Finished tasks
        let finished = store.data.tasks
            .filter(\.isFinished)
            .sorted { ($0.finishedAt ?? .distantPast) > ($1.finishedAt ?? .distantPast) }
        if !finished.isEmpty {
            let finishedItem = NSMenuItem(title: "Finished", action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            for task in finished {
                let projectName = store.project(of: task)?.name ?? "—"
                let row = item("\(task.name) (\(projectName)) — \(Format.duration(task.totalTime)), finished \(Format.date(task.finishedAt ?? Date()))",
                               #selector(AppDelegate.reopenTask(_:)))
                row.representedObject = task.id.uuidString
                submenu.addItem(row)
            }
            let hint = NSMenuItem(title: "Click a task to reopen it", action: nil, keyEquivalent: "")
            hint.isEnabled = false
            submenu.addItem(hint)
            finishedItem.submenu = submenu
            menu.addItem(finishedItem)
        }

        // Grand total
        let grand = store.grandTotals()
        menu.addItem(disabled("Total: \(Format.duration(grand.time)) · $\(Format.moneyString(grand.money))"))
        menu.addItem(.separator())

        menu.addItem(item("New Project…", #selector(AppDelegate.newProject(_:))))
        menu.addItem(item("New Task…", #selector(AppDelegate.newTask(_:))))
        menu.addItem(item("Manage Projects & Tasks…", #selector(AppDelegate.openManage(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Export CSV…", #selector(AppDelegate.exportCSV(_:))))

        let overlayItem = item("Show Overlay", #selector(AppDelegate.toggleOverlay(_:)))
        if let appDelegate = target, appDelegate.overlay.isVisible {
            overlayItem.state = .on
        }
        menu.addItem(overlayItem)
        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Tock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }
}
