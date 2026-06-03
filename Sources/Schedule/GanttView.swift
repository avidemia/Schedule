import SwiftUI

struct GanttView: View {
    @Environment(AppStore.self) private var store
    let projectID: UUID

    private let labelWidth: CGFloat = 180
    private let dayWidth: CGFloat = 44
    private let rowHeight: CGFloat = 34
    private let headerHeight: CGFloat = 28

    var body: some View {
        let rows = ganttRows()
        if rows.isEmpty {
            ContentUnavailableView("Nothing to chart",
                                   systemImage: "chart.bar.xaxis",
                                   description: Text("Add tasks with estimates, due dates, or scheduled slots."))
        } else {
            let range = dateRange(rows)
            let dayCount = max(1, range.days)
            let width = labelWidth + CGFloat(dayCount) * dayWidth
            let height = headerHeight + CGFloat(rows.count) * rowHeight
            ScrollView([.horizontal, .vertical]) {
                Canvas { ctx, _ in
                    draw(ctx: ctx, rows: rows, start: range.start, dayCount: dayCount)
                }
                .frame(width: width, height: height)
            }
            .background(Color(NSColor.textBackgroundColor))
        }
    }

    // MARK: - Row model

    private struct Row: Identifiable {
        let id: UUID
        let task: TaskItem
        let depth: Int
        let bar: (start: Date, end: Date)?
        let hasUnmetPrereqs: Bool
    }

    private func ganttRows() -> [Row] {
        var rows: [Row] = []
        func walk(_ task: TaskItem) {
            rows.append(Row(id: task.id,
                            task: task,
                            depth: store.depth(of: task),
                            bar: barRange(for: task),
                            hasUnmetPrereqs: !store.unmetPrerequisites(of: task).isEmpty))
            for child in store.subtasks(of: task.id) { walk(child) }
        }
        for t in store.topLevelTasks(in: projectID) { walk(t) }
        return rows
    }

    /// Derive a time span for a task: scheduled slots win, else due-date minus estimate.
    private func barRange(for task: TaskItem) -> (start: Date, end: Date)? {
        let slots = store.slots(for: task.id)
        if let first = slots.first, let last = slots.max(by: { $0.end < $1.end }) {
            return (first.start, last.end)
        }
        if let due = task.dueDate {
            let mins = task.estimateMinutes > 0 ? task.estimateMinutes : 60
            return (due.adding(minutes: -mins), due)
        }
        return nil
    }

    // MARK: - Date axis

    private func dateRange(_ rows: [Row]) -> (start: Date, days: Int) {
        let cal = Calendar.current
        let bars = rows.compactMap { $0.bar }
        let today = cal.startOfDay(for: Date())
        let minDate = bars.map { $0.start }.min() ?? today
        let maxDate = bars.map { $0.end }.max() ?? cal.date(byAdding: .day, value: 7, to: today)!
        let start = cal.startOfDay(for: min(minDate, today))
        let endDay = cal.startOfDay(for: maxDate)
        let days = (cal.dateComponents([.day], from: start, to: endDay).day ?? 7) + 2
        return (start, max(days, 3))
    }

    private func x(for date: Date, start: Date) -> CGFloat {
        let minutes = date.timeIntervalSince(start) / 60
        return labelWidth + CGFloat(minutes) / (60 * 24) * dayWidth
    }

    // MARK: - Drawing

    private func draw(ctx: GraphicsContext, rows: [Row], start: Date, dayCount: Int) {
        let cal = Calendar.current
        let totalHeight = headerHeight + CGFloat(rows.count) * rowHeight

        // day gridlines + labels
        let df = DateFormatter(); df.dateFormat = "EEE d"
        for d in 0..<dayCount {
            let day = cal.date(byAdding: .day, value: d, to: start)!
            let xPos = labelWidth + CGFloat(d) * dayWidth
            var line = Path()
            line.move(to: CGPoint(x: xPos, y: 0))
            line.addLine(to: CGPoint(x: xPos, y: totalHeight))
            ctx.stroke(line, with: .color(.gray.opacity(0.18)), lineWidth: 1)
            ctx.draw(Text(df.string(from: day)).font(.ox(11)).foregroundStyle(.secondary),
                     at: CGPoint(x: xPos + dayWidth / 2, y: headerHeight / 2))

            if cal.isDateInToday(day) {
                var todayLine = Path()
                let tx = x(for: Date(), start: start)
                todayLine.move(to: CGPoint(x: tx, y: headerHeight))
                todayLine.addLine(to: CGPoint(x: tx, y: totalHeight))
                ctx.stroke(todayLine, with: .color(.red.opacity(0.5)), lineWidth: 1)
            }
        }

        // row separators + labels + bars
        var barRects: [UUID: CGRect] = [:]
        for (i, row) in rows.enumerated() {
            let yTop = headerHeight + CGFloat(i) * rowHeight
            let yMid = yTop + rowHeight / 2

            var sep = Path()
            sep.move(to: CGPoint(x: 0, y: yTop))
            sep.addLine(to: CGPoint(x: labelWidth + CGFloat(dayCount) * dayWidth, y: yTop))
            ctx.stroke(sep, with: .color(.gray.opacity(0.12)), lineWidth: 1)

            let title = row.task.title.isEmpty ? "Untitled" : row.task.title
            let indent = CGFloat(row.depth) * 14 + 8
            ctx.draw(Text(title).font(.ox(12)).foregroundStyle(row.task.isCompleted ? .secondary : .primary),
                     at: CGPoint(x: indent, y: yMid), anchor: .leading)

            if let bar = row.bar {
                let x0 = x(for: bar.start, start: start)
                let x1 = max(x0 + 6, x(for: bar.end, start: start))
                let rect = CGRect(x: x0, y: yTop + 6, width: x1 - x0, height: rowHeight - 12)
                barRects[row.id] = rect
                let base = store.displayColor(for: row.task)
                let fill = row.hasUnmetPrereqs ? Color.yellow.opacity(0.35) : base.opacity(0.35)
                let stroke = row.hasUnmetPrereqs ? Color.orange : base
                let rounded = Path(roundedRect: rect, cornerRadius: 5)
                ctx.fill(rounded, with: .color(fill))
                ctx.stroke(rounded, with: .color(stroke), lineWidth: 1)

                // progress overlay
                let p = store.progress(of: row.task)
                if p > 0 {
                    let pRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width * CGFloat(p), height: rect.height)
                    ctx.fill(Path(roundedRect: pRect, cornerRadius: 5), with: .color(base.opacity(0.55)))
                }
            }
        }

        // dependency arrows: from prereq bar (right) to dependent bar (left)
        for row in rows {
            guard let toRect = barRects[row.id] else { continue }
            for pid in row.task.prerequisiteIDs {
                guard let fromRect = barRects[pid] else { continue }
                let p0 = CGPoint(x: fromRect.maxX, y: fromRect.midY)
                let p1 = CGPoint(x: toRect.minX, y: toRect.midY)
                var path = Path()
                path.move(to: p0)
                let midX = (p0.x + p1.x) / 2
                path.addCurve(to: p1,
                              control1: CGPoint(x: midX, y: p0.y),
                              control2: CGPoint(x: midX, y: p1.y))
                ctx.stroke(path, with: .color(.secondary.opacity(0.7)),
                           style: StrokeStyle(lineWidth: 1.2, dash: [3, 2]))
                // arrowhead
                var head = Path()
                head.move(to: p1)
                head.addLine(to: CGPoint(x: p1.x - 6, y: p1.y - 3))
                head.addLine(to: CGPoint(x: p1.x - 6, y: p1.y + 3))
                head.closeSubpath()
                ctx.fill(head, with: .color(.secondary.opacity(0.7)))
            }
        }
    }
}
