import AppKit
import Carbon.HIToolbox
import SwiftUI

/// The Console dropdown: a transient custom popover rather than an NSMenu.
final class MenuBuilder: NSObject, NSWindowDelegate {
    private let panel = ConsolePopoverPanel()
    private weak var target: AppDelegate?
    private var anchorTop: CGFloat?
    private let layout = PopoverLayout()

    func configure(target: AppDelegate) {
        self.target = target
        panel.delegate = self
        let root = ConsolePopoverView(
            close: { [weak self] in self?.panel.orderOut(nil) },
            toggleTask: { [weak target] id in target?.startStopTask(id: id) },
            stop: { [weak target] in target?.stopRunning() },
            finish: { [weak target] in target?.finishRunning() },
            resume: { [weak target] in target?.resumeLast() },
            newTask: { [weak target] in target?.presentNewTask() },
            newProject: { [weak target] in target?.presentNewProject() },
            manage: { [weak target] in target?.openManage(nil) },
            export: { [weak target] in target?.exportCSV(nil) },
            toggleHUD: { [weak target] in target?.toggleOverlay(nil) },
            layout: layout
        )
        panel.contentView = NSHostingView(rootView: root)
    }

    func toggle(relativeTo button: NSStatusBarButton) {
        if panel.isVisible {
            panel.orderOut(nil)
            return
        }
        // An NSPanel is positioned in screen coordinates. This avoids the
        // unreliable coordinate conversion NSPopover performs for status-bar
        // buttons when its SwiftUI content has a dynamic height.
        guard let statusWindow = button.window else { return }
        let buttonRect = button.convert(button.bounds, to: nil)
        let screenRect = statusWindow.convertToScreen(buttonRect)
        let visible = (statusWindow.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        layout.maxListHeight = max(80, screenRect.minY - visible.minY - 4 - 8 - 340)
        let host = panel.contentView
        host?.layoutSubtreeIfNeeded()
        let fitting = host?.fittingSize ?? NSSize(width: 300, height: 460)
        let size = NSSize(width: 300, height: max(120, fitting.height))
        panel.setContentSize(size)
        let x = min(max(visible.minX + 8, screenRect.maxX - size.width), visible.maxX - size.width - 8)
        anchorTop = screenRect.minY - 4
        panel.setFrameTopLeftPoint(NSPoint(x: x, y: screenRect.minY - 4))
        panel.makeKeyAndOrderFront(nil)
    }

    func windowDidResize(_ notification: Notification) {
        guard let top = anchorTop, panel.frame.maxY != top else { return }
        panel.setFrameTopLeftPoint(NSPoint(x: panel.frame.minX, y: top))
    }

    func windowDidResignKey(_ notification: Notification) {
        panel.orderOut(nil)
    }
}

private final class ConsolePopoverPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 300, height: 400),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private struct ConsolePopoverView: View {
    let close: () -> Void
    let toggleTask: (UUID) -> Void
    let stop: () -> Void
    let finish: () -> Void
    let resume: () -> Void
    let newTask: () -> Void
    let newProject: () -> Void
    let manage: () -> Void
    let export: () -> Void
    let toggleHUD: () -> Void
    @ObservedObject var layout: PopoverLayout
    @ObservedObject private var store = Store.shared
    @State private var eventMonitor: Any?
    @State private var listHeight = CGFloat.greatestFiniteMagnitude

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(spacing: 0) {
                if let running = store.runningTask(), let project = store.project(of: running) {
                    RunningCard(task: running, project: project, date: context.date, stop: perform(stop), finish: perform(finish))
                } else {
                    IdleCard(lastTask: store.lastWorkedTask(), resume: perform(resume))
                }
                ScrollView {
                    ProjectsList(toggleTask: { id in let action = perform { toggleTask(id) }; action() })
                        .background(GeometryReader { Color.clear.preference(key: ListHeightKey.self, value: $0.size.height) })
                }
                .frame(height: min(listHeight, layout.maxListHeight))
                .onPreferenceChange(ListHeightKey.self) { listHeight = $0 }
                Divider().overlay(Console.border)
                VStack(spacing: 0) {
                    PopoverActionRow(label: "new task", shortcut: "⌘N", action: perform(newTask))
                    PopoverActionRow(label: "new project", shortcut: "⇧⌘N", action: perform(newProject))
                    PopoverActionRow(label: "manage", shortcut: "⌘M", action: perform(manage))
                    PopoverActionRow(label: "export csv", shortcut: "⌘E", action: perform(export))
                    PopoverActionRow(label: "hud", shortcut: OverlayPanel.sharedVisible ? "[on]" : "[off]", accentShortcut: true, action: perform(toggleHUD))
                }
                .padding(.vertical, 4)
                Divider().overlay(Console.border)
                PopoverActionRow(label: "quit", shortcut: "⌘Q", muted: true) { NSApp.terminate(nil) }
                    .padding(.vertical, 4)
            }
            .frame(width: 300)
            .background(Console.paper)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Console.ink, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .onAppear(perform: installKeyMonitor)
        .onDisappear(perform: removeKeyMonitor)
    }

    private func perform(_ action: @escaping () -> Void) -> () -> Void {
        // Run the store/window action before dismissing the transient popover.
        // Dismissing first can cause AppKit to discard the click responder.
        { action(); close() }
    }

    private func installKeyMonitor() {
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window is ConsolePopoverPanel else { return event }
            if event.keyCode == UInt16(kVK_Escape) { close(); return nil }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if let chars = event.charactersIgnoringModifiers, let number = Int(chars), (1...9).contains(number) {
                let tasks = Store.shared.data.projects.flatMap { Store.shared.tasks(of: $0.id).filter { !$0.isFinished } }
                if number <= tasks.count { toggleTask(tasks[number - 1].id) }
                return nil
            }
            if flags == [.shift], event.charactersIgnoringModifiers?.lowercased() == "f" {
                finish(); return nil
            }
            if flags == [.command, .shift], event.charactersIgnoringModifiers?.lowercased() == "n" {
                newProject(); return nil
            }
            if flags == [.command] {
                switch event.charactersIgnoringModifiers?.lowercased() {
                case "n": newTask(); return nil
                case "m": manage(); return nil
                case "e": export(); return nil
                case "q": NSApp.terminate(nil); return nil
                case "w": close(); return nil
                default: break
                }
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
    }
}

final class PopoverLayout: ObservableObject {
    @Published var maxListHeight: CGFloat = 400
}

private struct ListHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct RunningCard: View {
    let task: Task
    let project: Project
    let date: Date
    let stop: () -> Void
    let finish: () -> Void

    var body: some View {
        let store = Store.shared
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                HStack(spacing: 6) {
                    Circle().fill(Console.coral).frame(width: 6, height: 6)
                    ConsoleMicroLabel(text: "rec", color: Console.paper.opacity(0.55))
                }
                Spacer()
                ConsoleMicroLabel(text: project.name, color: Console.paper.opacity(0.55))
                    .lineLimit(1)
            }
            Text(task.name).font(Console.grotesk(14, weight: .medium)).padding(.top, 8)
            HStack(alignment: .lastTextBaseline) {
                Text(Format.duration(store.runningTaskElapsed(now: date)))
                    .font(Console.mono(26)).monospacedDigit()
                Spacer()
                Text(Console.money(store.runningEarnings(now: date)))
                    .font(Console.mono(14)).monospacedDigit().foregroundStyle(Console.paper.opacity(0.8))
            }
            .padding(.top, 4)
            HStack(spacing: 6) {
                RunningCardButton(title: "STOP", shortcut: "⌥⌘S", action: stop)
                RunningCardButton(title: "FINISH", shortcut: "⇧F", action: finish)
            }.padding(.top, 12)
        }
        .foregroundStyle(Console.paper)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Console.ink)
    }
}

private struct RunningCardButton: View {
    let title: String
    let shortcut: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title); Text(shortcut).opacity(0.5)
            }.font(Console.mono(11)).frame(maxWidth: .infinity, minHeight: 26)
        }
        .buttonStyle(ConsoleOutlinedButton(foreground: Console.paper, border: Console.paper.opacity(0.4)))
    }
}

private struct IdleCard: View {
    let lastTask: Task?
    let resume: () -> Void
    var body: some View {
        HStack {
            ConsoleMicroLabel(text: "idle", color: Console.paper.opacity(0.55))
            Spacer()
            if let lastTask {
                Button("RESUME \(lastTask.name.uppercased())  ⌥⌘S", action: resume)
                    .font(Console.mono(11)).lineLimit(1)
                    .buttonStyle(ConsoleOutlinedButton(foreground: Console.paper, border: Console.paper.opacity(0.4)))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Console.ink)
    }
}

private struct ProjectsList: View {
    let toggleTask: (UUID) -> Void
    var body: some View {
        let store = Store.shared
        VStack(spacing: 0) {
            ForEach(store.data.projects) { project in
                let totals = store.totals(projectID: project.id)
                HStack {
                    ConsoleMicroLabel(text: project.name)
                    Spacer()
                    Text("\(Format.duration(totals.time)) \(Console.money(totals.money))")
                        .font(Console.mono(10)).foregroundStyle(Console.tertiary).monospacedDigit()
                        .lineLimit(1).layoutPriority(1)
                }
                .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 2)
                let tasks = store.tasks(of: project.id).filter { !$0.isFinished }
                if tasks.isEmpty {
                    Text("— no tasks").font(Console.mono(11)).foregroundStyle(Console.muted)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 40).padding(.vertical, 3)
                } else {
                    ForEach(tasks) { task in
                        let index = store.data.projects.flatMap { store.tasks(of: $0.id).filter { !$0.isFinished } }.firstIndex(where: { $0.id == task.id })! + 1
                        PopoverTaskRow(task: task, index: index, toggle: { toggleTask(task.id) })
                    }
                }
            }
        }.padding(.vertical, 4)
    }
}

private struct PopoverTaskRow: View {
    let task: Task
    let index: Int
    let toggle: () -> Void
    var body: some View {
        let store = Store.shared
        let running = store.data.runningTaskID == task.id
        Button(action: toggle) {
            HStack(spacing: 10) {
                ConsoleKeyBadge(text: index <= 9 ? "\(index)" : "")
                Text(task.name).font(Console.grotesk(12, weight: running ? .semibold : .regular)).lineLimit(1)
                Spacer()
                Text(Format.duration(store.time(of: task)))
                    .font(Console.mono(11)).foregroundStyle(Console.secondary).monospacedDigit()
            }.padding(.horizontal, 14).frame(height: 26)
        }
        .buttonStyle(ConsoleRowButtonStyle(base: running ? Console.runningRow : .clear))
        .foregroundStyle(Console.ink)
    }
}

private struct PopoverActionRow: View {
    let label: String
    let shortcut: String
    var accentShortcut = false
    var muted = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack { Text(label); Spacer(); Text(shortcut).foregroundStyle(accentShortcut ? Console.ink : Console.muted) }
                .font(Console.mono(11)).frame(height: 24).padding(.horizontal, 14)
        }
        .buttonStyle(ConsoleRowButtonStyle(base: .clear, textColor: muted ? Console.secondary : Console.ink))
    }
}
