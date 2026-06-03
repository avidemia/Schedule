import SwiftUI

struct TaskInspectorView: View {
    @Environment(AppStore.self) private var store
    let taskID: UUID

    @State private var draft = TaskItem(title: "")
    @State private var hasDueDate = false

    var body: some View {
        Form {
            titleSection
            colorSection
            estimateSection
            progressSection
            dependenciesSection
            scheduleSection
            timeTrackingSection
            Section {
                Button("Delete Task", role: .destructive) {
                    store.deleteTask(taskID)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: loadDraft)
        .onChange(of: taskID) { _, _ in loadDraft() }
        .onChange(of: draft) { _, new in store.update(new) }
    }

    // MARK: - Sections

    private var titleSection: some View {
        Section("Task") {
            TextField("Title", text: $draft.title)
            VStack(alignment: .leading) {
                Text("Notes").font(.ox(12)).foregroundStyle(.secondary)
                TextEditor(text: $draft.notes)
                    .frame(minHeight: 60)
                    .font(.ox(16))
            }
            Toggle("Completed", isOn: $draft.isCompleted)
            Toggle("Has due date", isOn: $hasDueDate)
                .onChange(of: hasDueDate) { _, on in
                    draft.dueDate = on ? (draft.dueDate ?? Date().floored(toMinutes: 15)) : nil
                }
            if hasDueDate {
                DatePicker("Due", selection: Binding(
                    get: { draft.dueDate ?? Date() },
                    set: { draft.dueDate = $0 }
                ), displayedComponents: [.date, .hourAndMinute])
            }
        }
    }

    private var colorSection: some View {
        Section("Color") {
            ColorPicker("Task color", selection: Binding(
                get: { draft.colorHex.flatMap { Color(hex: $0) } ?? Theme.accent },
                set: { draft.colorHex = $0.hexString }
            ), supportsOpacity: false)
            if draft.colorHex != nil {
                Button("Use default color") { draft.colorHex = nil }
                    .font(.ox(12))
            } else {
                Text("Subtasks inherit this color, fading with each level.")
                    .font(.ox(12)).foregroundStyle(.secondary)
            }
        }
    }

    private var estimateSection: some View {
        Section("Estimate") {
            HStack {
                Text("Duration")
                Spacer()
                DurationStepper(minutes: $draft.estimateMinutes)
            }
        }
    }

    private var progressSection: some View {
        Section("Progress") {
            Picker("Mode", selection: $draft.progressMode) {
                ForEach(ProgressMode.allCases) { Text($0.label).tag($0) }
            }
            switch draft.progressMode {
            case .manual:
                VStack(alignment: .leading) {
                    Slider(value: $draft.manualProgress, in: 0...1)
                    Text("\(Int(draft.manualProgress * 100))%")
                        .font(.ox(12).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            case .auto:
                let kids = store.subtasks(of: taskID)
                if kids.isEmpty {
                    Text("Add subtasks to track progress automatically.")
                        .font(.ox(12)).foregroundStyle(.secondary)
                } else {
                    let done = kids.filter { $0.isCompleted }.count
                    Text("\(done)/\(kids.count) subtasks done")
                        .font(.ox(12)).foregroundStyle(.secondary)
                }
            case .timeBased:
                let logged = store.loggedMinutes(for: taskID)
                Text("\(Format.duration(minutes: logged)) logged of \(Format.duration(minutes: draft.estimateMinutes)) estimated")
                    .font(.ox(12)).foregroundStyle(.secondary)
            }
            ProgressBar(value: store.progress(of: currentTask))
                .frame(height: 8)
        }
    }

    private var dependenciesSection: some View {
        Section("Prerequisites") {
            ForEach(draft.prerequisiteIDs, id: \.self) { pid in
                if let p = store.task(pid) {
                    HStack {
                        Image(systemName: p.isCompleted ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(p.isCompleted ? .green : .secondary)
                        Text(p.title)
                        Spacer()
                        Button {
                            store.removePrerequisite(pid, from: taskID)
                            loadDraft()
                        } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                    }
                }
            }
            Menu("Add Prerequisite") {
                ForEach(candidatePrerequisites) { cand in
                    Button(cand.title.isEmpty ? "Untitled" : cand.title) {
                        store.addPrerequisite(cand.id, to: taskID)
                        loadDraft()
                    }
                }
            }
            .disabled(candidatePrerequisites.isEmpty)
        }
    }

    private var scheduleSection: some View {
        Section("Scheduled Slots") {
            let slots = store.slots(for: taskID)
            if slots.isEmpty {
                Text("Add a time to do this task — it will appear on the calendar.")
                    .font(.ox(12)).foregroundStyle(.secondary)
            }
            ForEach(slots) { slot in
                SlotRow(slot: slot)
            }
            Button("Add Time") {
                let start = nextSlotStart()
                let mins = draft.estimateMinutes > 0 ? draft.estimateMinutes : 60
                store.addSlot(taskID: taskID, start: start, end: start.adding(minutes: mins))
            }
        }
    }

    /// A sensible default start for a new slot: next top-of-hour from now.
    private func nextSlotStart() -> Date {
        let cal = Calendar.current
        let base = cal.date(bySetting: .minute, value: 0, of: Date()) ?? Date()
        let next = base > Date() ? base : base.adding(minutes: 60)
        return next.floored(toMinutes: 15)
    }

    private var timeTrackingSection: some View {
        Section("Time Tracking") {
            let logged = store.loggedMinutes(for: taskID)
            let isRunning = store.runningLog?.taskID == taskID
            HStack {
                Text("Logged")
                Spacer()
                Text(Format.duration(minutes: logged)).monospacedDigit()
            }
            Button {
                if isRunning { store.stopTimer() } else { store.startTimer(for: taskID) }
            } label: {
                Label(isRunning ? "Stop Timer" : "Start Timer",
                      systemImage: isRunning ? "stop.circle.fill" : "play.circle.fill")
            }
            .tint(isRunning ? .red : Theme.accent)
        }
    }

    // MARK: - Helpers

    private var currentTask: TaskItem {
        store.task(taskID) ?? draft
    }

    private var candidatePrerequisites: [TaskItem] {
        guard let pid = draft.projectID else { return [] }
        return store.tasks
            .filter { $0.projectID == pid && $0.id != taskID }
            .filter { !draft.prerequisiteIDs.contains($0.id) }
            .filter { store.canAddPrerequisite($0.id, to: taskID) }
            .sorted { $0.order < $1.order }
    }

    private func loadDraft() {
        if let t = store.task(taskID) {
            draft = t
            hasDueDate = t.dueDate != nil
        }
    }
}

/// One editable scheduled time. Uses local state so the date/duration pickers
/// don't fight a write-through binding, and resyncs if the slot changes elsewhere
/// (e.g. dragged on the calendar).
private struct SlotRow: View {
    @Environment(AppStore.self) private var store
    let slot: TimeSlot
    @State private var start: Date
    @State private var minutes: Int

    init(slot: TimeSlot) {
        self.slot = slot
        _start = State(initialValue: slot.start)
        _minutes = State(initialValue: max(15, slot.durationMinutes))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                DatePicker("When", selection: $start,
                           displayedComponents: [.date, .hourAndMinute])
                Button { store.deleteSlot(slot.id) } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Remove this time")
            }
            HStack {
                Text("Duration").foregroundStyle(.secondary)
                Spacer()
                DurationStepper(minutes: $minutes)
            }
        }
        .padding(.vertical, 2)
        .onChange(of: start) { _, new in commit(start: new, minutes: minutes) }
        .onChange(of: minutes) { _, new in commit(start: start, minutes: new) }
        .onChange(of: slot.start) { _, new in if new != start { start = new } }
        .onChange(of: slot.durationMinutes) { _, new in
            let m = max(15, new); if m != minutes { minutes = m }
        }
    }

    private func commit(start: Date, minutes: Int) {
        var s = slot
        s.start = start
        s.end = start.adding(minutes: minutes)
        store.updateSlot(s)
    }
}
