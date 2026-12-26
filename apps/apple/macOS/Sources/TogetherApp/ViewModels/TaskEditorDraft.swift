import Combine
import Foundation
import TogetherCore

/// The web form edits local civil time. Keep the original instant for untouched dates.
@MainActor final class TaskEditorDraft: ObservableObject {
    private let task: TodoTask?
    private let clock = DateFormatter()
    let values: [String: String]

    init(task: TodoTask?, engine: ReplicaEngine) {
        self.task = task
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.timeZone = .current
        clock.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let rule = task?.recurrenceRuleId.flatMap { engine.snapshot.rules[$0] }
        let assigned = task == nil ? engine.identity.descriptor.userId : task?.assignedTo
        values = ["title": task?.title ?? "", "notes": task?.notes ?? "", "assigned": assigned?.uuidString ?? "",
                  "hasDue": String(task?.dueAt != nil), "done": String(task?.status == .completed),
                  "date": clock.string(from: task?.dueAt ?? engine.dateProvider.now().addingTimeInterval(86400)),
                  "mode": rule?.mode.rawValue ?? "none", "unit": rule?.unit.rawValue ?? "day",
                  "interval": String(rule?.interval ?? 1)]
    }

    func date(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        if raw == values["date"], let original = task?.dueAt { return original }
        guard let value = clock.date(from: raw), clock.string(from: value) == raw else { return nil }
        return value
    }

    func save(_ form: [String: String], model: ApplicationModel) throws {
        let engine = model.engine
        let assigned = UUID(uuidString: form["assigned"] ?? "")
        let due = form["hasDue"] == "true" ? date(form["date"]) : nil
        guard let title = form["title"], !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let notes = form["notes"], let mode = form["mode"], let completed = Bool(form["done"] ?? ""),
              mode == "none" || RecurrenceMode(rawValue: mode) != nil,
              let unit = RecurrenceUnit(rawValue: form["unit"] ?? ""),
              let interval = Int(form["interval"] ?? ""), (1...99).contains(interval),
              form["hasDue"] == "false" || due != nil,
              assigned == task?.assignedTo || assigned == nil || engine.sharedSpace.memberIds.contains(where: { $0 == assigned })
        else { throw TogetherError.invalid(Copy.text("copy.error.c9e9d90c0c38")) }
        let recurrence = RecurrenceMode(rawValue: mode).map { RecurrenceDraft(mode: $0, unit: unit, interval: interval) }
        if let task {
            guard let current = engine.snapshot.tasks[task.id], current.deletedAt == nil,
                  !completed || current.visibleStatus(at: model.currentDate) != .scheduled else {
                throw TogetherError.invalid(Copy.text("copy.error.c9e9d90c0c38"))
            }
            try engine.editTask(task.id, title: title, notes: notes, assignedTo: assigned, dueAt: due, recurrence: recurrence)
            if completed != (task.status == .completed), let edited = engine.snapshot.tasks[task.id], completed != (edited.status == .completed) {
                try model.setTaskCompleted(edited, completed: completed)
            }
        } else {
            try engine.createTask(title: title, notes: notes, assignedTo: assigned, dueAt: due, recurrence: recurrence)
        }
    }
}
