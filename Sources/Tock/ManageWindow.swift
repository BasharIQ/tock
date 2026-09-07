import AppKit
import SwiftUI

final class ManageWindowController {
    lazy var window: NSWindow = {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 540),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Manage Projects & Tasks"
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
    @State private var data = Store.shared.data
    @State private var selectedProjectID: UUID?
    @State private var showNewProject = false

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedProjectID) {
                ForEach(data.projects) { project in
                    HStack {
                        TextField("Name", text: Binding(
                            get: { project.name },
                            set: { Store.shared.renameProject(id: project.id, name: $0) }
                        ))
                        .textFieldStyle(.plain)
                        Spacer()
                        Text("$\(Format.moneyString(project.hourlyRate))/h")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .tag(project.id)
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button {
                        showNewProject = true
                    } label: {
                        Label("New Project", systemImage: "plus")
                    }
                    Spacer()
                    let grand = Store.shared.grandTotals()
                    Text("Total \(Format.duration(grand.time)) · $\(Format.moneyString(grand.money))")
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .padding(8)
            }
        } detail: {
            if let pid = selectedProjectID, let project = data.projects.first(where: { $0.id == pid }) {
                ProjectDetailView(project: project)
            } else {
                Text("Select a project")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 760, minHeight: 500)
        .onReceive(NotificationCenter.default.publisher(for: Store.changedNotification)) { _ in
            data = Store.shared.data
            if let pid = selectedProjectID, !data.projects.contains(where: { $0.id == pid }) {
                selectedProjectID = nil
            }
        }
        .sheet(isPresented: $showNewProject) {
            NewProjectSheet()
        }
    }
}

struct ProjectDetailView: View {
    let project: Project
    @State private var showNewTask = false

    var body: some View {
        let store = Store.shared
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.name).font(.title2).bold()
                    let totals = store.totals(projectID: project.id)
                    Text("\(Format.duration(totals.time)) tracked · $\(Format.moneyString(totals.money))")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 4) {
                    Text("$").foregroundStyle(.secondary)
                    TextField("Rate", value: Binding(
                        get: { project.hourlyRate },
                        set: { store.setRate(projectID: project.id, rate: $0) }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 80)
                    Text("/h").foregroundStyle(.secondary)
                }
                Button {
                    showNewTask = true
                } label: {
                    Label("New Task", systemImage: "plus")
                }
                .padding(.leading, 8)
            }
            .padding()
            Divider()
            List {
                let tasks = store.tasks(of: project.id)
                if tasks.isEmpty {
                    Text("No tasks yet — add one with “New Task”.")
                        .foregroundStyle(.secondary)
                }
                ForEach(tasks) { task in
                    TaskRow(task: task)
                }
            }
            .listStyle(.inset)
        }
        .sheet(isPresented: $showNewTask) {
            NewTaskSheet(project: project)
        }
    }
}

struct TaskRow: View {
    let task: Task
    @State private var expanded = false

    var body: some View {
        let store = Store.shared
        let isRunning = store.data.runningTaskID == task.id
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    store.toggle(taskID: task.id)
                } label: {
                    Image(systemName: isRunning ? "pause.circle.fill" : "play.circle")
                        .foregroundStyle(isRunning ? Color.red : Color.green)
                }
                .buttonStyle(.plain)
                .font(.title3)
                .help(isRunning ? "Stop" : "Start")

                TextField("Task name", text: Binding(
                    get: { task.name },
                    set: { store.renameTask(id: task.id, name: $0) }
                ))
                .textFieldStyle(.plain)

                Spacer()

                Text("\(Format.duration(task.totalTime)) · $\(Format.moneyString(store.earnings(task: task)))")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                Button {
                    expanded.toggle()
                } label: {
                    Image(systemName: expanded ? "chevron.down.circle" : "chevron.right.circle")
                }
                .buttonStyle(.plain)
                .help("Sessions")

                Menu {
                    if task.isFinished {
                        Button("Reopen") { store.reopen(taskID: task.id) }
                    } else {
                        Button("Finish") { store.finish(taskID: task.id) }
                    }
                    Divider()
                    Button("Delete", role: .destructive) { store.deleteTask(id: task.id) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuIndicator(.hidden)
                .fixedSize()
            }
            if task.isFinished {
                Label("Finished \(Format.dateTime(task.finishedAt ?? Date()))", systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
            if expanded {
                SessionsEditor(task: task)
            }
        }
        .padding(.vertical, 2)
    }
}

struct SessionsEditor: View {
    let task: Task

    var body: some View {
        let store = Store.shared
        VStack(alignment: .leading, spacing: 6) {
            Text("Sessions")
                .font(.caption)
                .foregroundStyle(.secondary)
            if task.sessions.isEmpty {
                Text("No sessions recorded yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(task.sessions.indices, id: \.self) { index in
                HStack(spacing: 6) {
                    DatePicker("Start", selection: Binding(
                        get: { task.sessions[index].start },
                        set: { store.updateSession(taskID: task.id, index: index,
                                                   start: $0, end: task.sessions[index].end) }
                    ), displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    Text("→").foregroundStyle(.secondary)
                    DatePicker("End", selection: Binding(
                        get: { task.sessions[index].end },
                        set: { store.updateSession(taskID: task.id, index: index,
                                                   start: task.sessions[index].start, end: $0) }
                    ), displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    Text(Format.duration(task.sessions[index].duration))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Button {
                        store.deleteSession(taskID: task.id, index: index)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
            Button("Add session (last hour)") {
                let now = Date()
                store.addSession(taskID: task.id, start: now.addingTimeInterval(-3600), end: now)
            }
            .font(.caption)
        }
        .padding(8)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
        .cornerRadius(8)
    }
}

struct NewProjectSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var rate = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Project").font(.headline)
            TextField("Project name", text: $name)
            HStack {
                Text("Hourly rate")
                TextField("0", text: $rate)
                    .frame(width: 100)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Create") {
                    Store.shared.addProject(
                        name: name.trimmingCharacters(in: .whitespaces),
                        hourlyRate: Double(rate.replacingOccurrences(of: ",", with: ".")) ?? 0
                    )
                    dismiss()
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 340)
    }
}

struct NewTaskSheet: View {
    let project: Project
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Task in “\(project.name)”").font(.headline)
            TextField("Task name", text: $name)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Create") {
                    Store.shared.addTask(name: name.trimmingCharacters(in: .whitespaces), projectID: project.id)
                    dismiss()
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 340)
    }
}
