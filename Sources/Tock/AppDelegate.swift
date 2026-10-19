import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store.shared
    var statusItem: NSStatusItem!
    let menuBuilder = MenuBuilder()
    lazy var overlay = OverlayPanel()
    var manageWindowController: ManageWindowController?
    var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Console.registerFonts()
        if let logo = AppIcon.logo { NSApp.applicationIconImage = logo }
        NSApp.mainMenu = makeMainMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.toolTip = "Tock — ⌥⌘S to start/stop"
        }
        menuBuilder.configure(target: self)
        if UserDefaults.standard.bool(forKey: OverlayPanel.visibleKey) { overlay.toggle() }

        if !HotKeyCenter.shared.register(handler: { [weak self] in self?.toggleRunningShortcut() }) {
            alert("The global keybind ⌥⌘S could not be registered — it may already be used by another app. You can still start/stop from the menu bar.")
        }

        if let backup = store.backupURL {
            alert("Tock couldn't read its data file, so it started fresh. The old file was kept at \(backup.path).")
        }
        if store.saveError != nil { alertSaveFailed() }

        NotificationCenter.default.addObserver(forName: Store.changedNotification, object: nil, queue: .main) { [weak self] _ in self?.tick() }
        NotificationCenter.default.addObserver(forName: Store.saveFailedNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.async { self?.alertSaveFailed() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        tick()
    }

    private func makeMainMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let appMenu = NSMenu(title: "Tock")
        appMenu.addItem(withTitle: "Quit Tock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let main = NSMenu()
        for menu in [appMenu, edit, window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }

    private func tick() {
        guard let button = statusItem?.button else { return }
        let running = store.isRunning
        let title = running
            ? "\(Format.duration(store.runningTaskElapsed())) · \(Console.money(store.runningEarnings()))"
            : "Tock"
        button.image = statusPill(title: title, running: running)
        statusItem.length = button.image?.size.width ?? NSStatusItem.variableLength
        button.toolTip = running ? (store.runningTask()?.name ?? "Tock") : "Tock — ⌥⌘S to start/stop"
    }

    private func statusPill(title: String, running: Bool) -> NSImage {
        let font = Console.monoNSFont(12)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(calibratedWhite: 0.957, alpha: 1)]
        let textSize = (title as NSString).size(withAttributes: attributes)
        let size = NSSize(width: ceil(textSize.width) + 30, height: 22)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor(calibratedWhite: 0.102, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 4, yRadius: 4).fill()
        (running ? NSColor(calibratedRed: 1, green: 0.353, blue: 0.282, alpha: 1) : NSColor(calibratedWhite: 0.63, alpha: 1)).setFill()
        NSBezierPath(ovalIn: NSRect(x: 8, y: 8, width: 6, height: 6)).fill()
        (title as NSString).draw(at: NSPoint(x: 20, y: 4), withAttributes: attributes)
        image.unlockFocus()
        image.isTemplate = false
        return image
    }

    @objc func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        menuBuilder.toggle(relativeTo: button)
    }

    // MARK: - Tracking actions

    /// Global hotkey: stop if running, otherwise resume the last worked task.
    func toggleRunningShortcut() {
        if store.isRunning {
            store.stop()
        } else if let last = store.lastWorkedTask() {
            store.start(taskID: last.id)
        } else {
            alert("No tasks yet. Create one from the Tock menu.")
        }
    }

    func startStopTask(id: UUID) {
        store.toggle(taskID: id)
    }

    func stopRunning() {
        store.stop()
    }

    func finishRunning() {
        guard let task = store.runningTask() else { return }
        store.finish(taskID: task.id)
    }

    func resumeLast() {
        guard let task = store.lastWorkedTask() else { return }
        store.start(taskID: task.id)
    }

    // Compatibility selectors for menu-style actions and keyboard commands.
    @objc func startStopTask(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, let uuid = UUID(uuidString: id) else { return }
        startStopTask(id: uuid)
    }
    @objc func stopRunning(_ sender: Any?) { stopRunning() }
    @objc func finishRunning(_ sender: Any?) { finishRunning() }
    @objc func resumeLast(_ sender: NSMenuItem) { resumeLast() }

    // MARK: - Windows & export

    func presentNewProject() {
        openManage(nil)
        DispatchQueue.main.async { NotificationCenter.default.post(name: .tockShowNewProject, object: nil) }
    }

    func presentNewTask() {
        openManage(nil)
        let projectID = (store.runningTask() ?? store.lastWorkedTask())?.projectID
        DispatchQueue.main.async { NotificationCenter.default.post(name: .tockShowNewTask, object: projectID) }
    }

    @objc func newProject(_ sender: Any?) { presentNewProject() }
    @objc func newTask(_ sender: Any?) { presentNewTask() }

    @objc func openManage(_ sender: Any?) {
        if manageWindowController == nil { manageWindowController = ManageWindowController() }
        manageWindowController?.show()
    }

    @objc func exportCSV(_ sender: Any?) { CSVExporter.export(store: store) }
    @objc func toggleOverlay(_ sender: Any?) { overlay.toggle() }

    func alert(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Tock"
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func alertSaveFailed() {
        guard let error = store.saveError else { return }
        alert("Tock couldn't save your data, so recent changes may be lost when it quits. \(error.localizedDescription)")
    }
}
