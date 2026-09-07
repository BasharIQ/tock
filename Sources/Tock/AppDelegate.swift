import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store.shared
    var statusItem: NSStatusItem!
    let menuBuilder = MenuBuilder()
    lazy var overlay = OverlayPanel()
    var manageWindowController: ManageWindowController?
    var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.title = "⏱"
            button.toolTip = "Tock — ⌥⌘S to start/stop"
        }
        statusItem.menu = NSMenu()
        statusItem.menu?.delegate = menuBuilder
        menuBuilder.target = self

        let hotkeyRegistered = HotKeyCenter.shared.register { [weak self] in
            self?.toggleRunningShortcut()
        }
        if !hotkeyRegistered {
            alert("The global keybind ⌥⌘S could not be registered — it may already be used by another app. You can still start/stop from the menu bar.")
        }

        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        tick()
    }

    private func tick() {
        guard let button = statusItem?.button else { return }
        if store.isRunning {
            button.title = "▶ \(Format.duration(store.runningTaskElapsed())) · $\(Format.moneyString(store.runningEarnings()))"
            button.toolTip = store.runningTask()?.name ?? "Tock"
        } else {
            button.title = "⏱"
            button.toolTip = "Tock — ⌥⌘S to start/stop"
        }
    }

    // MARK: - Tracking actions

    /// Global hotkey: stop if running, otherwise resume the last worked task.
    func toggleRunningShortcut() {
        if store.isRunning {
            store.stop()
        } else if let last = store.lastWorkedTask() {
            store.start(taskID: last.id)
        } else {
            alert("No tasks yet. Create one from the Tock menu (New Project… / New Task…).")
        }
    }

    @objc func startStopTask(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, let uuid = UUID(uuidString: id) else { return }
        store.toggle(taskID: uuid)
    }

    @objc func stopRunning(_ sender: NSMenuItem) {
        store.stop()
    }

    @objc func finishRunning(_ sender: NSMenuItem) {
        guard let task = store.runningTask() else { return }
        store.finish(taskID: task.id)
    }

    @objc func resumeLast(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, let uuid = UUID(uuidString: id) else { return }
        store.start(taskID: uuid)
    }

    @objc func reopenTask(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, let uuid = UUID(uuidString: id) else { return }
        store.reopen(taskID: uuid)
    }

    // MARK: - Windows & export

    @objc func newProject(_ sender: NSMenuItem) {
        let alert = NSAlert()
        alert.messageText = "New Project"
        alert.informativeText = "The hourly rate is used to compute earnings for this project's tasks."
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")

        let name = NSTextField(frame: NSRect(x: 0, y: 30, width: 240, height: 24))
        name.placeholderString = "Project name"
        let rate = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        rate.placeholderString = "Hourly rate (optional)"
        let stack = NSStackView(views: [name, rate])
        stack.orientation = .vertical
        stack.alignment = .leading
        alert.accessoryView = stack

        if alert.runModal() == .alertFirstButtonReturn, !name.stringValue.trimmingCharacters(in: .whitespaces).isEmpty {
            store.addProject(name: name.stringValue.trimmingCharacters(in: .whitespaces),
                             hourlyRate: Double(rate.stringValue.replacingOccurrences(of: ",", with: ".")) ?? 0)
        }
    }

    @objc func newTask(_ sender: NSMenuItem) {
        let alert = NSAlert()
        alert.messageText = "New Task"
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")

        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 28, width: 240, height: 26))
        popup.addItems(withTitles: store.data.projects.map(\.name))
        let name = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        name.placeholderString = "Task name"
        let stack = NSStackView(views: [popup, name])
        stack.orientation = .vertical
        stack.alignment = .leading
        alert.accessoryView = stack

        if alert.runModal() == .alertFirstButtonReturn {
            let trimmed = name.stringValue.trimmingCharacters(in: .whitespaces)
            let index = popup.indexOfSelectedItem
            if !trimmed.isEmpty, index >= 0, index < store.data.projects.count {
                store.addTask(name: trimmed, projectID: store.data.projects[index].id)
            }
        }
    }

    @objc func openManage(_ sender: NSMenuItem) {
        if manageWindowController == nil {
            manageWindowController = ManageWindowController()
        }
        manageWindowController?.show()
    }

    @objc func exportCSV(_ sender: NSMenuItem) {
        CSVExporter.export(store: store)
    }

    @objc func toggleOverlay(_ sender: NSMenuItem) {
        overlay.toggle()
    }

    // MARK: - Helpers

    func alert(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Tock"
        alert.informativeText = message
        alert.runModal()
    }
}
