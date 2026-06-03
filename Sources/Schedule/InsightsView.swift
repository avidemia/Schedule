import SwiftUI

struct InsightsView: View {
    @Environment(AppStore.self) private var store
    let projectID: UUID

    var body: some View {
        let rows = trackedTasks()
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                summary(rows)
                if rows.isEmpty {
                    ContentUnavailableView("No data yet",
                                           systemImage: "chart.line.uptrend.xyaxis",
                                           description: Text("Estimate tasks and log time (start/stop timer) to compare estimate vs. actual."))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else {
                    Text("Estimate vs. Actual").font(.ox(15, .semibold))
                    ForEach(rows) { row in
                        comparisonRow(row)
                    }
                }
            }
            .padding(16)
        }
    }

    private struct Row: Identifiable {
        let id: UUID
        let title: String
        let estimate: Int
        let actual: Int
    }

    private func trackedTasks() -> [Row] {
        store.tasks
            .filter { $0.projectID == projectID }
            .compactMap { t in
                let logged = store.loggedMinutes(for: t.id)
                guard t.estimateMinutes > 0, logged > 0 || t.isCompleted else { return nil }
                return Row(id: t.id,
                          title: t.title.isEmpty ? "Untitled" : t.title,
                          estimate: t.estimateMinutes,
                          actual: logged)
            }
            .sorted { $0.title < $1.title }
    }

    @ViewBuilder
    private func summary(_ rows: [Row]) -> some View {
        let totalEst = rows.reduce(0) { $0 + $1.estimate }
        let totalAct = rows.reduce(0) { $0 + $1.actual }
        HStack(spacing: 12) {
            statCard("Tasks tracked", "\(rows.count)")
            statCard("Estimated", Format.duration(minutes: totalEst))
            statCard("Logged", Format.duration(minutes: totalAct))
            statCard("Accuracy", accuracyLabel(est: totalEst, act: totalAct))
        }
    }

    private func statCard(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.ox(12)).foregroundStyle(.secondary)
            Text(value).font(.ox(18, .semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
    }

    private func accuracyLabel(est: Int, act: Int) -> String {
        guard est > 0, act > 0 else { return "—" }
        let ratio = Double(act) / Double(est)
        let pct = Int((ratio - 1) * 100)
        if abs(pct) <= 10 { return "On target" }
        return pct > 0 ? "+\(pct)% over" : "\(pct)% under"
    }

    private func comparisonRow(_ row: Row) -> some View {
        let maxVal = max(row.estimate, row.actual, 1)
        let over = row.actual > Int(Double(row.estimate) * 1.1)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(row.title).font(.ox(15))
                Spacer()
                Text("\(Format.duration(minutes: row.actual)) / \(Format.duration(minutes: row.estimate))")
                    .font(.ox(12).monospacedDigit())
                    .foregroundStyle(over ? .orange : .secondary)
            }
            bar(label: "Est", value: row.estimate, max: maxVal, color: .gray)
            bar(label: "Act", value: row.actual, max: maxVal, color: over ? .orange : .accentColor)
        }
        .padding(10)
        .background(Color(NSColor.controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
    }

    private func bar(label: String, value: Int, max: Int, color: Color) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.ox(11)).foregroundStyle(.secondary).frame(width: 26, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.15))
                    Capsule().fill(color)
                        .frame(width: geo.size.width * CGFloat(value) / CGFloat(max))
                }
            }
            .frame(height: 12)
        }
    }
}
