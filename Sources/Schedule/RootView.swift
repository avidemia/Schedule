import SwiftUI

enum MainTab: String, CaseIterable, Identifiable {
    case tasks, calendar, gantt, insights
    var id: String { rawValue }
    var title: String {
        switch self {
        case .tasks: return "Tasks"
        case .calendar: return "Calendar"
        case .gantt: return "Timeline"
        case .insights: return "Insights"
        }
    }
    var icon: String {
        switch self {
        case .tasks: return "checklist"
        case .calendar: return "calendar"
        case .gantt: return "chart.bar.xaxis"
        case .insights: return "chart.line.uptrend.xyaxis"
        }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @State private var selectedProjectID: UUID?
    @State private var selectedTaskID: UUID?
    @State private var tab: MainTab = .tasks
    @State private var renamingProjectID: UUID?
    @State private var renameText: String = ""

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detail
        }
        .onAppear(perform: bootstrap)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        List(selection: $selectedProjectID) {
            Section("Projects") {
                ForEach(store.sortedProjects) { project in
                    projectRow(project)
                        .tag(project.id)
                }
            }
        }
        .listStyle(.sidebar)
        .tint(Theme.accent)
        .frame(minWidth: 200)
        .safeAreaInset(edge: .bottom) {
            Button {
                let p = store.addProject(name: "New Project")
                selectedProjectID = p.id
                beginRename(p)
            } label: {
                Label("New Project", systemImage: "plus")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.borderless)
            .padding(10)
        }
    }

    @ViewBuilder
    private func projectRow(_ project: Project) -> some View {
        let count = store.topLevelTasks(in: project.id).count
        HStack(spacing: 8) {
            Image(systemName: "folder.fill")
                .foregroundStyle(Palette.color(for: project.id))
            if renamingProjectID == project.id {
                TextField("Name", text: $renameText, onCommit: { commitRename(project) })
                    .textFieldStyle(.roundedBorder)
            } else {
                Text(project.name)
                    .fontWeight(.medium)
                Spacer()
                Text("\(count)")
                    .font(.ox(12).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.15), in: Capsule())
            }
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("Rename") { beginRename(project) }
            Button("Delete", role: .destructive) {
                store.deleteProject(project)
                if selectedProjectID == project.id {
                    selectedProjectID = store.sortedProjects.first?.id
                }
            }
        }
    }

    // MARK: - Detail

    @ViewBuilder
    private var detail: some View {
        if let pid = selectedProjectID,
           let project = store.projects.first(where: { $0.id == pid }) {
            VStack(spacing: 0) {
                projectHeader(project)

                tabBar
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)

                Divider()

                switch tab {
                case .tasks:
                    TaskListView(projectID: pid, selectedTaskID: $selectedTaskID)
                case .calendar:
                    CalendarView(projectID: pid)
                case .gantt:
                    GanttView(projectID: pid)
                case .insights:
                    InsightsView(projectID: pid)
                }
            }
        } else {
            ContentUnavailableView("No Project Selected",
                                   systemImage: "folder",
                                   description: Text("Create or pick a project on the left."))
        }
    }

    /// Custom segmented tab bar (uses Oxygen — the native segmented control ignores it).
    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(MainTab.allCases) { t in
                let selected = tab == t
                Button {
                    tab = t
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: t.icon)
                        Text(t.title).font(.ox(15, .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(selected ? Theme.accent : Color.clear,
                                in: RoundedRectangle(cornerRadius: 7))
                    .foregroundStyle(selected ? Color.white : .primary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color(NSColor.controlBackgroundColor),
                    in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.separator, lineWidth: 1))
    }

    private func projectHeader(_ project: Project) -> some View {
        let tops = store.topLevelTasks(in: project.id)
        let done = tops.filter { $0.isCompleted }.count
        let frac = tops.isEmpty ? 0 : Double(done) / Double(tops.count)
        return HStack(spacing: 14) {
            Image(systemName: "folder.fill")
                .font(.ox(20))
                .foregroundStyle(Palette.color(for: project.id))
            VStack(alignment: .leading, spacing: 3) {
                Text(project.name).font(.ox(20, .bold))
                Text(tops.isEmpty ? "No tasks yet" : "\(done) of \(tops.count) done")
                    .font(.ox(12)).foregroundStyle(.secondary)
            }
            Spacer()
            ProgressRing(value: frac, tint: Theme.accent).frame(width: 40, height: 40)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(Theme.headerGradient)
    }

    // MARK: - Helpers

    private func bootstrap() {
        if selectedProjectID == nil {
            selectedProjectID = store.sortedProjects.first?.id
        }
    }

    private func beginRename(_ project: Project) {
        renameText = project.name
        renamingProjectID = project.id
    }

    private func commitRename(_ project: Project) {
        let name = renameText.trimmingCharacters(in: .whitespaces)
        store.renameProject(project.id, to: name.isEmpty ? project.name : name)
        renamingProjectID = nil
    }
}
