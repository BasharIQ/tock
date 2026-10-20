import AppKit
import SwiftUI

final class ManageWindowController {
    lazy var window: NSWindow = {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titleVisibility = .hidden
        window.toolbar = NSToolbar(identifier: "TockManage")
        window.toolbarStyle = .unifiedCompact
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = NSColor(calibratedWhite: 0.957, alpha: 1)
        window.minSize = NSSize(width: 760, height: 500)
        window.contentView = NSHostingView(rootView: ManageView())
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }()

    func show() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct ManageView: View {
    @ObservedObject private var store = Store.shared
    @State private var selectedProjectID: UUID?
    @State private var sheet: ManageSheet?
    @State private var projectToDelete: Project?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    ConsoleMicroLabel(text: "tock / manage", color: Console.secondary)
                    Spacer()
                }
                .frame(height: 38)
                .overlay(alignment: .bottom) { Rectangle().fill(Console.ink).frame(height: 1) }

                HStack(spacing: 0) {
                    sidebar.frame(width: 200)
                    Rectangle().fill(Console.border).frame(width: 1)
                    detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Console.paper)
            .foregroundStyle(Console.ink)
        }
        .ignoresSafeArea()
        .frame(minWidth: 760, minHeight: 500)
        .onReceive(NotificationCenter.default.publisher(for: .tockShowNewProject)) { _ in sheet = .newProject }
        .onReceive(NotificationCenter.default.publisher(for: .tockShowNewTask)) { note in
            if let id = note.object as? UUID { selectedProjectID = id }
            sheet = .newTask
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .newProject:
                NewProjectSheet { selectedProjectID = $0 }
            case .newTask:
                if let project = selectedProject {
                    NewTaskSheet(projects: data.projects, projectID: project.id) { selectedProjectID = $0 }
                }
            }
        }
        .alert("Delete \"\(projectToDelete?.name ?? "")\"?", isPresented: Binding(get: { projectToDelete != nil }, set: { if !$0 { projectToDelete = nil } })) {
            Button("Delete", role: .destructive) { if let project = projectToDelete { Store.shared.deleteProject(id: project.id) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its tasks and all their tracked time will be deleted too.")
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            ConsoleMicroLabel(text: "projects").padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 4)
            ForEach(data.projects) { project in
                ProjectSidebarRow(project: project, selected: selectedProject?.id == project.id,
                                  delete: data.projects.count > 1 ? { projectToDelete = project } : nil) {
                    selectedProjectID = project.id
                }
            }
            Button { sheet = .newProject } label: {
                Text("+ new project").font(Console.mono(11)).foregroundStyle(Console.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).frame(height: 30)
            }.buttonStyle(.plain).keyboardShortcut("n", modifiers: [.command, .shift])
            Spacer()
            VStack(alignment: .leading, spacing: 2) {
                ConsoleMicroLabel(text: "all time")
                let totals = store.grandTotals()
                Text(Format.duration(totals.time)).font(Console.mono(11)).monospacedDigit()
                Text(Console.money(totals.money)).font(Console.mono(11)).monospacedDigit()
                HStack(spacing: 6) {
                    ConsoleMicroLabel(text: "currency")
                    TextField("none", text: Binding(get: { store.data.currencySymbol }, set: { store.setCurrencySymbol($0) }))
                        .textFieldStyle(.plain).font(Console.mono(11)).frame(width: 40)
                }.padding(.top, 8)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(12).overlay(alignment: .top) { Rectangle().fill(Console.border).frame(height: 1) }
        }
    }

    @ViewBuilder private var detail: some View {
        if let project = selectedProject {
            ProjectDetailView(project: project, showNewTask: { sheet = .newTask }).id(project.id)
        } else {
            Text("SELECT A PROJECT").font(Console.mono(11)).foregroundStyle(Console.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var data: StoreData { store.data }
    private var selectedProject: Project? { data.projects.first { $0.id == selectedProjectID } ?? data.projects.first }
}

private enum ManageSheet: Identifiable {
    case newProject, newTask
    var id: Self { self }
}

private struct ProjectSidebarRow: View {
    let project: Project
    let selected: Bool
    let delete: (() -> Void)?
    let select: () -> Void
    @State private var editing = false
    @State private var name = ""

    var body: some View {
        HStack {
            Group {
                if editing {
                    TextField("Project", text: $name, onCommit: commit).textFieldStyle(.plain).font(Console.grotesk(12, weight: .medium))
                        .onExitCommand { name = project.name; editing = false }
                } else {
                    Text(project.name).font(Console.grotesk(12, weight: .medium)).lineLimit(1).help(project.name)
                        .onTapGesture(count: 2) { name = project.name; editing = true }
                }
            }
            Spacer()
            Text(Console.rate(project.hourlyRate)).font(Console.mono(10)).opacity(0.7)
        }
        .padding(.horizontal, 12).frame(height: 30)
        .foregroundStyle(selected ? Console.paper : Console.ink)
        .background(selected ? Console.ink : .clear)
        .contentShape(Rectangle()).onTapGesture { select() }
        .contextMenu {
            Button("Rename") { name = project.name; editing = true }
            Button("Delete", role: .destructive) { delete?() }.disabled(delete == nil)
        }
        .onChange(of: editing) { newValue in if !newValue { commit() } }
    }
    private func commit() { if !name.trimmingCharacters(in: .whitespaces).isEmpty { Store.shared.renameProject(id: project.id, name: name.trimmingCharacters(in: .whitespaces)) }; editing = false }
}

struct ProjectDetailView: View {
    let project: Project
    let showNewTask: () -> Void
    @State private var expandedTaskID: UUID?
    @State private var taskToDelete: Task?

    var body: some View {
        let store = Store.shared
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(project.name).font(Console.grotesk(18, weight: .semibold)).lineLimit(1)
                let totals = store.totals(projectID: project.id)
                Text("\(Format.duration(totals.time)) · \(Console.money(totals.money))")
                    .font(Console.mono(12)).foregroundStyle(Console.secondary).monospacedDigit()
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    Text("rate").foregroundStyle(Console.tertiary)
                    Text(store.data.currencySymbol)
                    TextField("0", value: Binding(get: { project.hourlyRate }, set: { store.setRate(projectID: project.id, rate: $0) }), format: RateFormatStyle())
                        .textFieldStyle(.plain).frame(width: 52)
                }.font(Console.mono(11)).padding(.horizontal, 8).frame(height: 26).fixedSize()
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Console.controlBorder, lineWidth: 1))
                Button(action: showNewTask) {
                    HStack(spacing: 8) { Text("+ task"); Text("⌘N").opacity(0.5) }.font(Console.mono(11)).padding(.horizontal, 10).frame(height: 26)
                }.buttonStyle(.plain).foregroundStyle(Console.paper).background(Console.ink, in: RoundedRectangle(cornerRadius: 4))
                    .keyboardShortcut("n", modifiers: .command)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .overlay(alignment: .bottom) { Rectangle().fill(Console.border).frame(height: 1) }

            TaskTableHeader()
            ScrollView {
                LazyVStack(spacing: 0) {
                    let tasks = store.tasks(of: project.id).sorted { ($0.isFinished ? 1 : 0) < ($1.isFinished ? 1 : 0) }
                    if tasks.isEmpty {
                        Text("— no tasks").font(Console.mono(11)).foregroundStyle(Console.muted)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                    }
                    ForEach(tasks) { task in
                        ConsoleTaskRow(task: task, expanded: expandedTaskID == task.id,
                                       delete: { if store.time(of: task) > 0 { taskToDelete = task } else { store.deleteTask(id: task.id) } }) {
                            expandedTaskID = expandedTaskID == task.id ? nil : task.id
                        }
                    }
                }
            }
        }
        .alert("Delete \"\(taskToDelete?.name ?? "")\"?", isPresented: Binding(get: { taskToDelete != nil }, set: { if !$0 { taskToDelete = nil } })) {
            Button("Delete", role: .destructive) { if let task = taskToDelete { Store.shared.deleteTask(id: task.id) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its \(Format.duration(taskToDelete.map { Store.shared.time(of: $0) } ?? 0)) of tracked time will be deleted too.")
        }
    }
}

private struct TaskTableHeader: View {
    var body: some View {
        HStack(spacing: 10) {
            Text("").frame(width: 20); Text("TASK").frame(maxWidth: .infinity, alignment: .leading)
            Text("TIME").frame(width: 84, alignment: .trailing); Text("HRS").frame(width: 60, alignment: .trailing)
            Text("AMOUNT").frame(width: 84, alignment: .trailing); Text("STATUS").frame(width: 70, alignment: .leading)
        }.font(Console.mono(10)).tracking(1.2).foregroundStyle(Console.tertiary)
            .padding(.horizontal, 16).frame(height: 29).overlay(alignment: .bottom) { Rectangle().fill(Console.border).frame(height: 1) }
    }
}

private struct ConsoleTaskRow: View {
    let task: Task
    let expanded: Bool
    let delete: () -> Void
    let toggleExpanded: () -> Void
    @State private var editing = false
    @State private var name = ""

    var body: some View {
        let store = Store.shared
        let running = store.data.runningTaskID == task.id
        let elapsed = store.time(of: task)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                TaskControl(task: task, running: running)
                Group {
                    if editing {
                        TextField("Task", text: $name, onCommit: commit).textFieldStyle(.plain).font(Console.grotesk(12, weight: running ? .semibold : .regular))
                            .onExitCommand { editing = false }
                    } else {
                        HStack(spacing: 6) {
                            Text(expanded ? "▾" : "▸").font(Console.mono(10)).foregroundStyle(Console.muted)
                            Text(task.name).font(Console.grotesk(12, weight: running ? .semibold : .regular))
                            if let date = task.finishedAt { Text(Format.date(date)).font(Console.mono(10)).foregroundStyle(Console.muted) }
                        }.onTapGesture(count: 2) { startRename() }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).lineLimit(1)
                Text(Format.duration(elapsed)).frame(width: 84, alignment: .trailing)
                Text(String(format: "%.2f", Format.decimalHours(elapsed))).foregroundStyle(Console.secondary).frame(width: 60, alignment: .trailing)
                Text(Console.money(store.earnings(task: task))).frame(width: 84, alignment: .trailing)
                Text(task.isFinished ? "DONE" : (running ? "REC" : "OPEN")).font(Console.mono(10)).tracking(1.2)
                    .foregroundStyle(running ? Console.coral : Console.tertiary).frame(width: 70, alignment: .leading)
            }
            .font(Console.mono(12)).monospacedDigit().padding(.horizontal, 16).frame(height: 32)
            .foregroundStyle(task.isFinished ? Console.tertiary : Console.ink)
            .background(running ? Console.runningRow : .clear)
            .contentShape(Rectangle()).onTapGesture { if !editing { toggleExpanded() } }
            .contextMenu {
                if !task.isFinished { Button(running ? "Stop" : "Start") { store.toggle(taskID: task.id) } }
                Button("Rename") { startRename() }
                if task.isFinished { Button("Reopen") { store.reopen(taskID: task.id) } }
                else { Button("Finish") { store.finish(taskID: task.id) } }
                Divider(); Button("Delete…", role: .destructive, action: delete)
            }
            if expanded { SessionsEditor(task: task) }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Console.softBorder).frame(height: 1) }
    }
    private func startRename() { name = task.name; editing = true }
    private func commit() { if !name.trimmingCharacters(in: .whitespaces).isEmpty { Store.shared.renameTask(id: task.id, name: name.trimmingCharacters(in: .whitespaces)) }; editing = false }
}

private struct TaskControl: View {
    let task: Task
    let running: Bool

    var body: some View {
        Button {
            if task.isFinished { Store.shared.reopen(taskID: task.id) } else { Store.shared.toggle(taskID: task.id) }
        } label: {
            Group {
                if task.isFinished { Text("✓").font(Console.mono(11)) }
                else if running { RoundedRectangle(cornerRadius: 1).fill(Console.coral).frame(width: 6, height: 6) }
                else { Text("▶").font(Console.mono(7)).foregroundStyle(Console.tertiary) }
            }
            .frame(width: 16, height: 16)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(task.isFinished ? .clear : Console.controlBorder, lineWidth: 1))
            .frame(width: 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(task.isFinished ? "Reopen" : (running ? "Stop" : "Start"))
    }
}

struct SessionsEditor: View {
    let task: Task
    @ObservedObject private var store = Store.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(task.sessions.indices, id: \.self) { index in
                let session = task.sessions[index]
                HStack(spacing: 10) {
                    Text("└").foregroundStyle(Console.muted)
                    Text(SessionTime.day(session.start)).frame(width: 46, alignment: .leading)
                    SessionTimeField(date: session.start, day: session.start) { store.updateSession(taskID: task.id, index: index, start: $0, end: session.end) }
                    Text("→")
                    SessionTimeField(date: session.end, day: session.start) { store.updateSession(taskID: task.id, index: index, start: session.start, end: $0) }
                    Spacer(); Text(Format.duration(session.duration)).foregroundStyle(Console.ink)
                    Button("del") { store.deleteSession(taskID: task.id, index: index) }.buttonStyle(.plain).foregroundStyle(Console.muted)
                }.font(Console.mono(11)).frame(height: 22)
            }
            if store.data.runningTaskID == task.id, let start = store.data.runningStart {
                HStack(spacing: 10) {
                    Text("└").foregroundStyle(Console.muted)
                    Text(SessionTime.day(start)).frame(width: 46, alignment: .leading)
                    Text(SessionTime.time(start))
                    Text("→")
                    Text("now").foregroundStyle(Console.coral)
                    Spacer()
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(Format.duration(store.runningElapsed(now: context.date))).foregroundStyle(Console.ink)
                    }
                }.font(Console.mono(11)).frame(height: 22)
            } else if task.sessions.isEmpty {
                Text("— no sessions").font(Console.mono(11)).foregroundStyle(Console.muted).padding(.leading, 20)
            }
            Button("+ add session") { store.addPlaceholderSession(taskID: task.id) }.buttonStyle(.plain).font(Console.mono(11)).foregroundStyle(Console.tertiary).padding(.leading, 20).padding(.top, 2)
        }
        .padding(.top, 4).padding(.leading, 46).padding(.trailing, 16).padding(.bottom, 10)
        .foregroundStyle(Console.secondary)
    }
}

enum SessionTime {
    static func day(_ date: Date) -> String { formatted(date, "MMMd") }
    static func time(_ date: Date) -> String { formatted(date, "jmm") }
    private static func formatted(_ date: Date, _ template: String) -> String {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: date)
    }
}

private struct SessionTimeField: View {
    let date: Date
    let day: Date
    let set: (Date) -> Void
    @State private var editing = false
    @State private var draft = Date()

    var body: some View {
        Button { draft = date; editing = true } label: {
            Text(Calendar.current.isDate(date, inSameDayAs: day) ? SessionTime.time(date) : "\(SessionTime.day(date)) \(SessionTime.time(date))")
                .foregroundStyle(Console.ink)
                .overlay(alignment: .bottom) { DashedUnderline().stroke(Console.controlBorder, style: StrokeStyle(lineWidth: 1, dash: [2, 2])).frame(height: 1).offset(y: 2) }
        }
        .buttonStyle(.plain)
        .popover(isPresented: $editing, arrowEdge: .bottom) {
            SessionTimeEditor(draft: $draft, cancel: { editing = false }, save: { set(draft); editing = false })
        }
    }
}

struct SessionTimeEditor: View {
    @Binding var draft: Date
    let cancel: () -> Void
    let save: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DatePicker("", selection: $draft, displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
            HStack(spacing: 8) {
                Text("time").foregroundStyle(Console.tertiary)
                DatePicker("", selection: $draft, displayedComponents: .hourAndMinute).datePickerStyle(.field).labelsHidden()
            }
            HStack(spacing: 8) {
                Spacer()
                Button(action: cancel) { HStack(spacing: 6) { Text("cancel"); Text("esc").opacity(0.5) } }
                    .buttonStyle(ConsoleOutlinedButton(height: 26)).keyboardShortcut(.cancelAction)
                Button(action: save) { HStack(spacing: 6) { Text("set"); Text("↵").opacity(0.5) }.padding(.horizontal, 10).frame(height: 26) }
                    .buttonStyle(.plain).foregroundStyle(Console.paper).background(Console.ink, in: RoundedRectangle(cornerRadius: 4))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .font(Console.mono(11)).foregroundStyle(Console.ink)
        .fixedSize()
        .padding(12).background(Console.paper).environment(\.colorScheme, .light)
    }
}

private struct DashedUnderline: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

struct RateFormatStyle: ParseableFormatStyle {
    struct Strategy: ParseStrategy {
        func parse(_ value: String) throws -> Double {
            guard let rate = Format.parseRate(value) else { throw CocoaError(.formatting) }
            return rate
        }
    }

    var parseStrategy: Strategy { Strategy() }

    func format(_ value: Double) -> String {
        value == value.rounded() ? String(format: "%.0f", value) : Format.moneyString(value)
    }
}

struct NewProjectSheet: View {
    let created: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var rate = ""
    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    private var parsedRate: Double? { Format.parseRate(rate) }
    var body: some View {
        ConsoleSheet(title: "new project") {
            ConsoleField(label: "name", text: $name, placeholder: "project name")
            HStack(spacing: 8) {
                Text("rate").foregroundStyle(Console.tertiary).frame(width: 40, alignment: .leading)
                HStack(spacing: 6) { Text(Store.shared.data.currencySymbol).foregroundStyle(Console.tertiary); TextField("0", text: $rate).textFieldStyle(.plain).frame(width: 56); Text("/h").foregroundStyle(Console.tertiary) }
                    .font(Console.mono(12)).padding(.horizontal, 8).frame(height: 28).fixedSize()
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(parsedRate == nil ? Console.ink : Console.controlBorder, lineWidth: 1))
                if parsedRate == nil { Text("enter a number").font(Console.mono(11)).foregroundStyle(Console.tertiary) }
            }
        } buttons: {
            Button { dismiss() } label: { HStack(spacing: 6) { Text("cancel"); Text("esc").opacity(0.5) } }.buttonStyle(ConsoleOutlinedButton(height: 26)).keyboardShortcut(.cancelAction)
            Button { created(Store.shared.addProject(name: trimmedName, hourlyRate: parsedRate ?? 0).id); dismiss() } label: { HStack(spacing: 6) { Text("create"); Text("↵").opacity(0.5) } }
                .buttonStyle(.plain).foregroundStyle(Console.paper).padding(.horizontal, 10).frame(height: 26).background(Console.ink, in: RoundedRectangle(cornerRadius: 4))
                .disabled(trimmedName.isEmpty || parsedRate == nil).opacity(trimmedName.isEmpty || parsedRate == nil ? 0.4 : 1)
                .keyboardShortcut(.defaultAction)
        }
    }
}

struct NewTaskSheet: View {
    let projects: [Project]
    @State var projectID: UUID
    let created: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    var body: some View {
        ConsoleSheet(title: "new task") {
            ConsoleField(label: "name", text: $name, placeholder: "task name")
            HStack(spacing: 8) {
                Text("in").foregroundStyle(Console.tertiary).frame(width: 40, alignment: .leading)
                Picker("", selection: $projectID) { ForEach(projects) { Text($0.name).tag($0.id) } }.labelsHidden()
            }.font(Console.mono(12))
        } buttons: {
            Button { dismiss() } label: { HStack(spacing: 6) { Text("cancel"); Text("esc").opacity(0.5) } }.buttonStyle(ConsoleOutlinedButton(height: 26)).keyboardShortcut(.cancelAction)
            Button { Store.shared.addTask(name: name.trimmingCharacters(in: .whitespaces), projectID: projectID); created(projectID); dismiss() } label: { HStack(spacing: 6) { Text("create"); Text("↵").opacity(0.5) } }
                .buttonStyle(.plain).foregroundStyle(Console.paper).padding(.horizontal, 10).frame(height: 26).background(Console.ink, in: RoundedRectangle(cornerRadius: 4))
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty).opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
                .keyboardShortcut(.defaultAction)
        }
    }
}

private struct ConsoleSheet<Fields: View, Actions: View>: View {
    let title: String; @ViewBuilder let fields: Fields; @ViewBuilder let buttons: Actions
    var body: some View { VStack(alignment: .leading, spacing: 10) { ConsoleMicroLabel(text: title); fields; HStack { Spacer(); buttons } }.padding(14).frame(width: 360).font(Console.mono(12)).background(Console.paper).overlay(RoundedRectangle(cornerRadius: 6).stroke(Console.ink, lineWidth: 1)) }
}
private struct ConsoleField: View {
    let label: String; @Binding var text: String; let placeholder: String
    var body: some View {
        HStack(spacing: 8) {
            Text(label).foregroundStyle(Console.tertiary).frame(width: 40, alignment: .leading)
            TextField(placeholder, text: $text).textFieldStyle(.plain).padding(.horizontal, 8).frame(height: 28)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Console.controlBorder, lineWidth: 1))
        }.font(Console.mono(12))
    }
}
