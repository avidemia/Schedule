import SwiftUI

struct CalendarView: View {
    @Environment(AppStore.self) private var store
    let projectID: UUID

    @State private var weekAnchor = Date()
    @State private var placingTaskID: UUID?
    @State private var editingSlotID: UUID?

    private let startHour = 0
    private let endHour = 24
    private let hourHeight: CGFloat = 44
    private let gutterWidth: CGFloat = 52

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            weekHeader
            Divider()
            ScrollView {
                grid
            }
        }
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 12) {
            Button { shiftWeek(-1) } label: { Image(systemName: "chevron.left") }
            Button("Today") { weekAnchor = Date() }
            Button { shiftWeek(1) } label: { Image(systemName: "chevron.right") }
            Text(weekRangeLabel).font(.ox(15, .semibold))
            Spacer()
            Picker("Place", selection: $placingTaskID) {
                Text("Place: none").tag(UUID?.none)
                ForEach(projectTasks) { t in
                    Text(t.title.isEmpty ? "Untitled" : t.title).tag(UUID?.some(t.id))
                }
            }
            .frame(maxWidth: 240)
            .help("Pick a task then click an empty slot to schedule it — or leave on \"none\" and click to add a standalone event.")
        }
        .padding(10)
    }

    private var weekHeader: some View {
        HStack(spacing: 0) {
            Spacer().frame(width: gutterWidth)
            ForEach(weekDays, id: \.self) { day in
                let today = Calendar.current.isDateInToday(day)
                Text(Format.dayShort.string(from: day))
                    .font(.ox(12, .semibold))
                    .foregroundStyle(today ? Color.accentColor : .primary)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 26)
        .background(.bar)
    }

    // MARK: - Grid

    private var grid: some View {
        HStack(alignment: .top, spacing: 0) {
            // hour gutter
            VStack(spacing: 0) {
                ForEach(startHour..<endHour, id: \.self) { h in
                    Text(String(format: "%02d:00", h))
                        .font(.ox(11))
                        .foregroundStyle(.secondary)
                        .frame(height: hourHeight, alignment: .top)
                        .frame(width: gutterWidth, alignment: .trailing)
                        .padding(.trailing, 4)
                }
            }
            ForEach(weekDays, id: \.self) { day in
                dayColumn(day)
                    .overlay(Divider(), alignment: .leading)
            }
        }
    }

    private func dayColumn(_ day: Date) -> some View {
        ZStack(alignment: .topLeading) {
            // hour gridlines + tap-to-create cells
            VStack(spacing: 0) {
                ForEach(startHour..<endHour, id: \.self) { h in
                    Button {
                        placeSlot(on: day, hour: h)
                    } label: {
                        Rectangle()
                            .fill(Color.clear)
                            .frame(maxWidth: .infinity)
                            .frame(height: hourHeight)
                            .overlay(Divider(), alignment: .top)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            // slot blocks
            ForEach(slots(on: day)) { slot in
                slotBlock(slot)
                    .offset(y: yOffset(for: slot.start))
            }
        }
        .frame(maxWidth: .infinity)
        .dropDestination(for: String.self) { items, location in
            guard let first = items.first, let id = UUID(uuidString: first) else { return false }
            store.rescheduleSlot(id, to: dropStart(on: day, y: location.y))
            return true
        }
    }

    private func slotBlock(_ slot: TimeSlot) -> some View {
        let task = slot.taskID.flatMap { store.task($0) }
        let title = task?.title ?? slot.title ?? "Event"
        let color = task.map { store.displayColor(for: $0) } ?? Theme.accent
        let h = max(20, CGFloat(slot.durationMinutes) / 60 * hourHeight)
        return Button {
            editingSlotID = slot.id
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(title.isEmpty ? "Untitled" : title)
                    .font(.ox(12, .semibold))
                    .lineLimit(1)
                Text("\(Format.time.string(from: slot.start))–\(Format.time.string(from: slot.end))")
                    .font(.ox(11))
                    .foregroundStyle(.secondary)
            }
            .padding(4)
            .frame(maxWidth: .infinity, minHeight: h, maxHeight: h, alignment: .topLeading)
            .background(color.opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(color, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 2)
        .draggable(slot.id.uuidString)
        .popover(isPresented: Binding(
            get: { editingSlotID == slot.id },
            set: { if !$0 { editingSlotID = nil } }
        )) {
            SlotEditor(slot: slot)
        }
    }

    // MARK: - Geometry & data

    private func yOffset(for date: Date) -> CGFloat {
        let cal = Calendar.current
        let comps = cal.dateComponents([.hour, .minute], from: date)
        let minutes = Double((comps.hour ?? 0) * 60 + (comps.minute ?? 0)) - Double(startHour * 60)
        return max(0, CGFloat(minutes) / 60 * hourHeight)
    }

    /// Map a drop y-position within a day column back to a 15-min-aligned start time.
    private func dropStart(on day: Date, y: CGFloat) -> Date {
        let cal = Calendar.current
        let totalMin = startHour * 60 + Int((y / hourHeight) * 60)
        let clamped = min(max(totalMin, 0), endHour * 60 - 15)
        var comps = cal.dateComponents([.year, .month, .day], from: day)
        comps.hour = clamped / 60
        comps.minute = clamped % 60
        let date = cal.date(from: comps) ?? day
        return date.floored(toMinutes: 15)
    }

    private func slots(on day: Date) -> [TimeSlot] {
        let cal = Calendar.current
        return store.timeSlots
            .filter { slot in
                if let tid = slot.taskID { return store.task(tid)?.projectID == projectID }
                return slot.projectID == projectID
            }
            .filter { cal.isDate($0.start, inSameDayAs: day) }
            .sorted { $0.start < $1.start }
    }

    private var projectTasks: [TaskItem] {
        store.tasks.filter { $0.projectID == projectID }.sorted { $0.order < $1.order }
    }

    private var weekDays: [Date] {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: weekAnchor)?.start ?? weekAnchor
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    private var weekRangeLabel: String {
        guard let first = weekDays.first, let last = weekDays.last else { return "" }
        let f = DateFormatter(); f.dateFormat = "d MMM"
        return "\(f.string(from: first)) – \(f.string(from: last))"
    }

    private func shiftWeek(_ delta: Int) {
        weekAnchor = Calendar.current.date(byAdding: .day, value: delta * 7, to: weekAnchor) ?? weekAnchor
    }

    private func placeSlot(on day: Date, hour: Int) {
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: day)
        comps.hour = hour; comps.minute = 0
        guard let start = cal.date(from: comps) else { return }
        if let taskID = placingTaskID, let task = store.task(taskID) {
            let mins = task.estimateMinutes > 0 ? task.estimateMinutes : 60
            store.addSlot(taskID: taskID, start: start, end: start.adding(minutes: mins))
        } else {
            // No task selected → create a standalone event and open the editor to name it.
            let ev = store.addEvent(title: "New Event", start: start,
                                    end: start.adding(minutes: 60), projectID: projectID)
            editingSlotID = ev.id
        }
    }
}

private struct SlotEditor: View {
    @Environment(AppStore.self) private var store
    let slot: TimeSlot
    @State private var start = Date()
    @State private var durationMinutes = 60
    @State private var title = ""

    private var taskTitle: String? { slot.taskID.flatMap { store.task($0) }?.title }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if slot.isEvent {
                TextField("Event title", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .font(.ox(15, .semibold))
            } else {
                Text(taskTitle ?? "Task").font(.ox(15, .semibold))
            }
            DatePicker("Start", selection: $start, displayedComponents: [.date, .hourAndMinute])
            HStack {
                Text("Duration"); Spacer()
                DurationStepper(minutes: $durationMinutes)
            }
            HStack {
                Button("Delete", role: .destructive) { store.deleteSlot(slot.id) }
                Spacer()
                Button("Save") { save() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 320)
        .onAppear {
            start = slot.start.floored(toMinutes: 15)
            durationMinutes = max(15, slot.durationMinutes)
            title = slot.title ?? ""
        }
    }

    private func save() {
        var s = slot
        s.start = start.floored(toMinutes: 15)
        s.end = s.start.adding(minutes: durationMinutes)
        if s.isEvent {
            s.title = title.trimmingCharacters(in: .whitespaces).isEmpty ? "Event" : title
        }
        store.updateSlot(s)
    }
}
