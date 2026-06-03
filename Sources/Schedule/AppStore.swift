import Foundation
import Observation

@MainActor
@Observable
final class AppStore {
    var projects: [Project] = []
    var tasks: [TaskItem] = []
    var timeSlots: [TimeSlot] = []
    var timeLogs: [TimeLog] = []

    @ObservationIgnored private var saveScheduled = false
    @ObservationIgnored private let storeURL: URL

    init(storeURL: URL? = nil) {
        self.storeURL = storeURL ?? Self.defaultStoreURL()
        load()
    }

    // MARK: - Persistence

    static func defaultStoreURL() -> URL {
        let fm = FileManager.default
        let base = (try? fm.url(for: .applicationSupportDirectory,
                                in: .userDomainMask,
                                appropriateFor: nil,
                                create: true)) ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("Schedule", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("schedule.json")
    }

    private func load() {
        guard let data = try? Data(contentsOf: storeURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(AppData.self, from: data) {
            projects = decoded.projects
            tasks = decoded.tasks
            timeSlots = decoded.timeSlots
            timeLogs = decoded.timeLogs
        }
    }

    /// Debounced save to avoid writing on every keystroke.
    func scheduleSave() {
        guard !saveScheduled else { return }
        saveScheduled = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            self.saveScheduled = false
            self.saveNow()
        }
    }

    func saveNow() {
        let snapshot = AppData(projects: projects, tasks: tasks,
                               timeSlots: timeSlots, timeLogs: timeLogs)
        let url = storeURL
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: url, options: .atomic)
    }

    // MARK: - Projects

    @discardableResult
    func addProject(name: String) -> Project {
        var p = Project(name: name, order: projects.count)
        if p.name.isEmpty { p.name = "New Project" }
        projects.append(p)
        scheduleSave()
        return p
    }

    func deleteProject(_ project: Project) {
        let removedTaskIDs = Set(tasks.filter { $0.projectID == project.id }.map(\.id))
        tasks.removeAll { $0.projectID == project.id }
        timeSlots.removeAll { slot in
            (slot.taskID.map { removedTaskIDs.contains($0) } ?? false) || slot.projectID == project.id
        }
        timeLogs.removeAll { removedTaskIDs.contains($0.taskID) }
        // drop dangling prerequisite refs
        for i in tasks.indices {
            tasks[i].prerequisiteIDs.removeAll { removedTaskIDs.contains($0) }
        }
        projects.removeAll { $0.id == project.id }
        scheduleSave()
    }

    func renameProject(_ id: UUID, to name: String) {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[i].name = name
        scheduleSave()
    }

    var sortedProjects: [Project] { projects.sorted { $0.order < $1.order } }

    // MARK: - Task queries

    func task(_ id: UUID) -> TaskItem? { tasks.first { $0.id == id } }

    /// Top-level tasks in a project, ordered.
    func topLevelTasks(in projectID: UUID) -> [TaskItem] {
        tasks.filter { $0.projectID == projectID && $0.parentID == nil }
            .sorted { $0.order < $1.order }
    }

    /// Direct children of a task, ordered.
    func subtasks(of parentID: UUID) -> [TaskItem] {
        tasks.filter { $0.parentID == parentID }.sorted { $0.order < $1.order }
    }

    /// Depth of a task: 0 top-level, 1 subtask, 2 sub-subtask.
    func depth(of task: TaskItem) -> Int {
        var d = 0
        var current = task
        while let pid = current.parentID, let parent = self.task(pid) {
            d += 1
            current = parent
            if d > 5 { break }
        }
        return d
    }

    func slots(for taskID: UUID) -> [TimeSlot] {
        timeSlots.filter { $0.taskID == taskID }.sorted { $0.start < $1.start }
    }

    func logs(for taskID: UUID) -> [TimeLog] {
        timeLogs.filter { $0.taskID == taskID }.sorted { $0.start < $1.start }
    }

    func loggedMinutes(for taskID: UUID) -> Int {
        logs(for: taskID).reduce(0) { $0 + $1.durationMinutes }
    }

    // MARK: - Task CRUD

    @discardableResult
    func addTask(title: String, projectID: UUID, parentID: UUID? = nil) -> TaskItem {
        let siblings: [TaskItem]
        if let parentID { siblings = subtasks(of: parentID) }
        else { siblings = topLevelTasks(in: projectID) }
        let order = (siblings.map(\.order).max() ?? -1) + 1
        var t = TaskItem(title: title, order: order, projectID: projectID, parentID: parentID)
        if t.title.isEmpty { t.title = "New Task" }
        tasks.append(t)
        scheduleSave()
        return t
    }

    func update(_ task: TaskItem) {
        guard let i = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks[i] = task
        scheduleSave()
    }

    func deleteTask(_ id: UUID) {
        // collect this task and all descendants
        var toRemove: Set<UUID> = [id]
        var frontier = [id]
        while let current = frontier.popLast() {
            for child in tasks where child.parentID == current {
                if toRemove.insert(child.id).inserted { frontier.append(child.id) }
            }
        }
        tasks.removeAll { toRemove.contains($0.id) }
        timeSlots.removeAll { $0.taskID.map { toRemove.contains($0) } ?? false }
        timeLogs.removeAll { toRemove.contains($0.taskID) }
        for i in tasks.indices {
            tasks[i].prerequisiteIDs.removeAll { toRemove.contains($0) }
        }
        scheduleSave()
    }

    func setCompleted(_ id: UUID, _ completed: Bool) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].isCompleted = completed
        scheduleSave()
    }

    // MARK: - Reordering

    func moveUp(_ id: UUID) { swapWithSibling(id, offset: -1) }
    func moveDown(_ id: UUID) { swapWithSibling(id, offset: 1) }

    func canMoveUp(_ task: TaskItem) -> Bool { siblingIndex(of: task).index > 0 }
    func canMoveDown(_ task: TaskItem) -> Bool {
        let info = siblingIndex(of: task)
        return info.index >= 0 && info.index < info.count - 1
    }

    private func siblingIndex(of task: TaskItem) -> (index: Int, count: Int) {
        let siblings = orderedSiblings(of: task)
        let idx = siblings.firstIndex(where: { $0.id == task.id }) ?? -1
        return (idx, siblings.count)
    }

    private func orderedSiblings(of task: TaskItem) -> [TaskItem] {
        if let pid = task.parentID { return subtasks(of: pid) }
        if let proj = task.projectID { return topLevelTasks(in: proj) }
        return []
    }

    /// Drag-and-drop reorder: move `id` to the position of `targetID` among shared
    /// siblings, respecting drag direction. No-op if the two are not siblings.
    func moveTask(_ id: UUID, onto targetID: UUID) {
        guard id != targetID,
              let dragged = task(id), let target = task(targetID),
              dragged.parentID == target.parentID,
              dragged.projectID == target.projectID else { return }
        var siblings = orderedSiblings(of: dragged)
        guard let from = siblings.firstIndex(where: { $0.id == id }),
              let targetIdx = siblings.firstIndex(where: { $0.id == targetID }) else { return }
        let moving = siblings.remove(at: from)
        var insertIdx = siblings.firstIndex(where: { $0.id == targetID }) ?? targetIdx
        if from < targetIdx { insertIdx += 1 } // dragging downward lands after the target
        siblings.insert(moving, at: min(insertIdx, siblings.count))
        for (i, s) in siblings.enumerated() {
            if let idx = tasks.firstIndex(where: { $0.id == s.id }) { tasks[idx].order = i }
        }
        scheduleSave()
    }

    private func swapWithSibling(_ id: UUID, offset: Int) {
        guard let task = task(id) else { return }
        let siblings = orderedSiblings(of: task)
        guard let idx = siblings.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + offset
        guard siblings.indices.contains(target) else { return }
        let aID = siblings[idx].id, bID = siblings[target].id
        guard let ia = tasks.firstIndex(where: { $0.id == aID }),
              let ib = tasks.firstIndex(where: { $0.id == bID }) else { return }
        let tmp = tasks[ia].order
        tasks[ia].order = tasks[ib].order
        tasks[ib].order = tmp
        scheduleSave()
    }

    // MARK: - Progress

    /// Effective progress 0.0...1.0 for a task using its chosen mode.
    func progress(of task: TaskItem) -> Double {
        switch task.progressMode {
        case .manual:
            return min(max(task.manualProgress, 0), 1)
        case .timeBased:
            guard task.estimateMinutes > 0 else { return task.isCompleted ? 1 : 0 }
            return min(Double(loggedMinutes(for: task.id)) / Double(task.estimateMinutes), 1)
        case .auto:
            let kids = subtasks(of: task.id)
            guard !kids.isEmpty else { return task.isCompleted ? 1 : 0 }
            let done = kids.filter { $0.isCompleted }.count
            return Double(done) / Double(kids.count)
        }
    }

    // MARK: - Dependencies

    func canAddPrerequisite(_ prereqID: UUID, to taskID: UUID) -> Bool {
        guard prereqID != taskID else { return false }
        // prevent cycles: prereqID must not (transitively) depend on taskID
        return !dependsOn(prereqID, ancestor: taskID)
    }

    /// Does `taskID` (transitively) have `target` as a prerequisite?
    private func dependsOn(_ taskID: UUID, ancestor target: UUID) -> Bool {
        var visited: Set<UUID> = []
        var frontier = [taskID]
        while let current = frontier.popLast() {
            guard visited.insert(current).inserted else { continue }
            guard let t = task(current) else { continue }
            if t.prerequisiteIDs.contains(target) { return true }
            frontier.append(contentsOf: t.prerequisiteIDs)
        }
        return false
    }

    func addPrerequisite(_ prereqID: UUID, to taskID: UUID) {
        guard canAddPrerequisite(prereqID, to: taskID),
              let i = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        if !tasks[i].prerequisiteIDs.contains(prereqID) {
            tasks[i].prerequisiteIDs.append(prereqID)
            scheduleSave()
        }
    }

    func removePrerequisite(_ prereqID: UUID, from taskID: UUID) {
        guard let i = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        tasks[i].prerequisiteIDs.removeAll { $0 == prereqID }
        scheduleSave()
    }

    /// Prerequisites that are not yet complete (drives soft warnings).
    func unmetPrerequisites(of task: TaskItem) -> [TaskItem] {
        task.prerequisiteIDs.compactMap { self.task($0) }.filter { !$0.isCompleted }
    }

    // MARK: - Time slots

    @discardableResult
    func addSlot(taskID: UUID, start: Date, end: Date) -> TimeSlot {
        let slot = TimeSlot(start: start, end: end, taskID: taskID)
        timeSlots.append(slot)
        scheduleSave()
        return slot
    }

    /// A standalone calendar event not attached to any task.
    @discardableResult
    func addEvent(title: String, start: Date, end: Date, projectID: UUID) -> TimeSlot {
        let slot = TimeSlot(start: start, end: end, taskID: nil,
                            title: title.isEmpty ? "New Event" : title, projectID: projectID)
        timeSlots.append(slot)
        scheduleSave()
        return slot
    }

    func updateSlot(_ slot: TimeSlot) {
        guard let i = timeSlots.firstIndex(where: { $0.id == slot.id }) else { return }
        timeSlots[i] = slot
        scheduleSave()
    }

    /// Move a slot to a new start time, preserving its duration (used by calendar drag).
    func rescheduleSlot(_ id: UUID, to newStart: Date) {
        guard let i = timeSlots.firstIndex(where: { $0.id == id }) else { return }
        let dur = timeSlots[i].end.timeIntervalSince(timeSlots[i].start)
        timeSlots[i].start = newStart
        timeSlots[i].end = newStart.addingTimeInterval(max(900, dur))
        scheduleSave()
    }

    func deleteSlot(_ id: UUID) {
        timeSlots.removeAll { $0.id == id }
        scheduleSave()
    }

    // MARK: - Time tracking

    var runningLog: TimeLog? { timeLogs.first { $0.isRunning } }

    func startTimer(for taskID: UUID) {
        stopTimer() // only one running at a time
        timeLogs.append(TimeLog(start: Date(), end: nil, taskID: taskID))
        scheduleSave()
    }

    func stopTimer() {
        guard let i = timeLogs.firstIndex(where: { $0.isRunning }) else { return }
        timeLogs[i].end = Date()
        scheduleSave()
    }

    func deleteLog(_ id: UUID) {
        timeLogs.removeAll { $0.id == id }
        scheduleSave()
    }
}
