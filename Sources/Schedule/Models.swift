import Foundation

enum ProgressMode: String, Codable, CaseIterable, Identifiable {
    case auto          // derived from subtask completion
    case manual        // user-set percentage
    case timeBased     // logged time vs. estimate

    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: return "From subtasks"
        case .manual: return "Manual %"
        case .timeBased: return "Time-based"
        }
    }
}

struct Project: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String = ""
    var order: Int = 0
    var createdAt: Date = Date()

    init(id: UUID = UUID(), name: String, order: Int = 0) {
        self.id = id
        self.name = name
        self.order = order
        self.createdAt = Date()
    }
}

struct TaskItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    var order: Int = 0
    var isCompleted: Bool = false
    var createdAt: Date = Date()

    /// Planned duration in minutes (15-min increments enforced by the UI).
    var estimateMinutes: Int = 0
    /// 0.0...1.0, used only when progressMode == .manual.
    var manualProgress: Double = 0
    var progressMode: ProgressMode = .auto
    var dueDate: Date?

    var projectID: UUID?
    /// nil for top-level tasks. 2-level depth is enforced in the store/UI.
    var parentID: UUID?
    /// Tasks that must be done before this one (soft dependency).
    var prerequisiteIDs: [UUID] = []
    /// Optional assigned color as "#RRGGBB". Subtasks inherit it (with added
    /// opacity per depth); nil falls back to the default accent.
    var colorHex: String?

    init(id: UUID = UUID(),
         title: String,
         order: Int = 0,
         projectID: UUID? = nil,
         parentID: UUID? = nil) {
        self.id = id
        self.title = title
        self.order = order
        self.projectID = projectID
        self.parentID = parentID
        self.createdAt = Date()
    }
}

struct TimeSlot: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var start: Date = Date()
    var end: Date = Date()
    /// nil => a standalone calendar event not tied to any task.
    var taskID: UUID?
    /// Title for standalone events (ignored when taskID is set).
    var title: String?
    /// Project association for standalone events (task slots inherit it from the task).
    var projectID: UUID?

    init(id: UUID = UUID(),
         start: Date,
         end: Date,
         taskID: UUID? = nil,
         title: String? = nil,
         projectID: UUID? = nil) {
        self.id = id
        self.start = start
        self.end = end
        self.taskID = taskID
        self.title = title
        self.projectID = projectID
    }

    var isEvent: Bool { taskID == nil }
    var durationMinutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }
}

struct TimeLog: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var start: Date = Date()
    /// nil while a timer is actively running.
    var end: Date?
    var taskID: UUID

    init(id: UUID = UUID(), start: Date, end: Date? = nil, taskID: UUID) {
        self.id = id
        self.start = start
        self.end = end
        self.taskID = taskID
    }

    var isRunning: Bool { end == nil }

    var durationMinutes: Int {
        let stop = end ?? Date()
        return max(0, Int(stop.timeIntervalSince(start) / 60))
    }
}

/// Codable container for the whole on-disk document.
struct AppData: Codable {
    var projects: [Project] = []
    var tasks: [TaskItem] = []
    var timeSlots: [TimeSlot] = []
    var timeLogs: [TimeLog] = []
}
