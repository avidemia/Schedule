import SwiftUI

struct TaskListView: View {
    @Environment(AppStore.self) private var store
    let projectID: UUID
    @Binding var selectedTaskID: UUID?

    @State private var expanded: Set<UUID> = []

    var body: some View {
        let topLevel = store.topLevelTasks(in: projectID)
        List {
            ForEach(topLevel) { task in
                row(task)
                if expanded.contains(task.id) {
                    ForEach(store.subtasks(of: task.id)) { sub in
                        row(sub)
                        if expanded.contains(sub.id) {
                            ForEach(store.subtasks(of: sub.id)) { leaf in
                                row(leaf)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom) { bottomBar }
        .inspector(isPresented: .constant(selectedTaskID != nil)) {
            if let id = selectedTaskID, store.tasks.contains(where: { $0.id == id }) {
                TaskInspectorView(taskID: id)
                    .inspectorColumnWidth(min: 280, ideal: 320, max: 420)
            } else {
                Text("Select a task")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ task: TaskItem) -> some View {
        TaskRow(task: task,
                depth: store.depth(of: task),
                isSelected: selectedTaskID == task.id,
                isExpanded: expanded.contains(task.id),
                toggleExpand: { toggle(task.id) })
            .contentShape(Rectangle())
            .onTapGesture { selectedTaskID = task.id }
            .draggable(task.id.uuidString)
            .dropDestination(for: String.self) { items, _ in
                guard let first = items.first, let dragged = UUID(uuidString: first) else { return false }
                store.moveTask(dragged, onto: task.id)
                return true
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
    }

    private var bottomBar: some View {
        HStack {
            Button {
                let t = store.addTask(title: "New Task", projectID: projectID)
                selectedTaskID = t.id
            } label: {
                Label("Add Task", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            Spacer()
        }
        .padding(10)
        .background(.bar)
    }

    private func toggle(_ id: UUID) {
        if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
    }
}

private struct TaskRow: View {
    @Environment(AppStore.self) private var store
    let task: TaskItem
    let depth: Int
    let isSelected: Bool
    let isExpanded: Bool
    let toggleExpand: () -> Void

    private var accent: Color { store.displayColor(for: task) }

    var body: some View {
        let kids = store.subtasks(of: task.id)
        let progress = store.progress(of: task)
        let unmet = store.unmetPrerequisites(of: task)
        let isTiming = store.runningLog?.taskID == task.id

        HStack(spacing: 8) {
            // leading color accent (all levels, faded by depth)
            RoundedRectangle(cornerRadius: 2)
                .fill(accent)
                .frame(width: 3, height: 22)

            // disclosure
            if !kids.isEmpty {
                Button(action: toggleExpand) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.ox(12, .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14)
                }
                .buttonStyle(.plain)
            } else {
                Spacer().frame(width: 14)
            }

            // completion
            Button {
                store.setCompleted(task.id, !task.isCompleted)
            } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.ox(16))
                    .foregroundStyle(task.isCompleted ? Theme.accent : Color.secondary)
            }
            .buttonStyle(.plain)

            // title + warnings + progress
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(task.title.isEmpty ? "Untitled" : task.title)
                        .font(.ox(16, depth == 0 ? .semibold : .regular))
                        .strikethrough(task.isCompleted, color: .secondary)
                        .foregroundStyle(task.isCompleted ? .secondary : .primary)
                    if isTiming {
                        Image(systemName: "timer").foregroundStyle(.orange).font(.ox(12))
                    }
                    if !unmet.isEmpty {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow).font(.ox(12))
                            .help("\(unmet.count) prerequisite(s) not done")
                    }
                }
                if progress > 0 {
                    HStack(spacing: 6) {
                        ProgressBar(value: progress, tint: accent).frame(width: 130)
                        Text("\(Int(progress * 100))%")
                            .font(.ox(11).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            if task.estimateMinutes > 0 {
                Text(Format.duration(minutes: task.estimateMinutes))
                    .font(.ox(12).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
            }
        }
        .padding(.leading, CGFloat(depth) * 20)
        .padding(.vertical, 7)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardCorner)
                .fill(isSelected ? Theme.accentSoft
                                 : Color(NSColor.controlBackgroundColor).opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardCorner)
                .stroke(isSelected ? Theme.accent.opacity(0.5) : Color.clear, lineWidth: 1)
        )
        .contextMenu { menu(kids: kids) }
    }

    @ViewBuilder
    private func menu(kids: [TaskItem]) -> some View {
        if depth < 2 {
            Button("Add Subtask") {
                store.addTask(title: "New Subtask", projectID: task.projectID ?? task.id, parentID: task.id)
            }
        }
        Button("Move Up") { store.moveUp(task.id) }
            .disabled(!store.canMoveUp(task))
        Button("Move Down") { store.moveDown(task.id) }
            .disabled(!store.canMoveDown(task))
        Divider()
        Button(task.isCompleted ? "Mark Incomplete" : "Mark Complete") {
            store.setCompleted(task.id, !task.isCompleted)
        }
        Divider()
        Button("Delete", role: .destructive) { store.deleteTask(task.id) }
    }
}
