import SwiftUI
import TogetherCore

@MainActor struct TaskListView {
    let model: ApplicationModel

    private struct Row: Encodable {
        let id, title, notes: String
        let details: [String]
        let scheduled, flexible: Bool
    }
    private struct Page: Encodable {
        let kind = "tasks"
        let heading = Copy.text("nav.plans")
        let filter, search, empty: String
        let anchor: String?
        let rows: [Row]
    }

    var screen: TogetherWebView {
        let tasks = model.taskFilter == .pending ? model.pendingTasks : model.completedTasks
        let page = Page(filter: model.taskFilter.rawValue, search: model.taskSearch,
            empty: model.taskFilter.emptyTitle, anchor: model.taskScrollAnchors[model.taskFilter]?.uuidString,
            rows: tasks.map(row))
        return TogetherWebView(page: page, perform: handle)
    }

    private func row(_ task: TodoTask) -> Row {
        let rule = task.recurrenceRuleId.flatMap { model.engine.snapshot.rules[$0] }
        var details = [String]()
        if let assigned = task.assignedTo { details.append(model.name(assigned)) }
        if let due = task.dueAt { details.append(Copy.date(due, includeTime: true)) }
        if let rule {
            details.append(rule.mode == .flexible ? Copy.text("copy.status.9622d2850be8") :
                Copy.format("copy.guidance.26272e530d64", String(rule.interval), rule.unit.displayName))
        }
        return Row(id: task.id.uuidString, title: task.title, notes: task.notes, details: details,
            scheduled: task.visibleStatus(at: model.currentDate) == .scheduled, flexible: rule?.mode == .flexible)
    }

    private func handle(_ command: TogetherWebView.Command) {
        guard model.sheet == nil, let value = command["value"] else { return }
        switch command["action"] {
        case "create" where model.taskFilter == .pending: model.newTask()
        case "filter": if let filter = TaskListFilter(rawValue: value) { model.taskFilter = filter }
        case "search": model.taskSearch = value
        default:
            guard let id = UUID(uuidString: value), let task = model.engine.snapshot.tasks[id],
                  task.deletedAt == nil, command["filter"] == model.taskFilter.rawValue,
                  (task.status == .completed) == (model.taskFilter == .completed) else { return }
            switch command["action"] {
            case "open": model.taskScrollAnchors[model.taskFilter] = id; model.show(.task(id))
            case "toggle" where task.visibleStatus(at: model.currentDate) != .scheduled: model.toggle(task)
            case "next" where task.recurrenceRuleId.flatMap({ model.engine.snapshot.rules[$0] })?.mode == .flexible:
                model.show(.nextTime(id))
            case "delete": model.perform { try model.engine.deleteTask(id) }
            default: break
            }
        }
    }
}
