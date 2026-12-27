import SwiftUI
import TogetherCore

struct PlanForm: Encodable {
    let kind = "editor"
    var token: String?
    let type: String
    let values: [String: String]
    var members: [[String: String]] = []
    var editing = false
    var scheduled = false
}

struct PlanEditor: View {
    @ObservedObject var model: ApplicationModel
    let page: PlanForm
    let save: ([String: String]) throws -> Void
    @State private var session = UUID().uuidString
    var body: some View {
        let request = model.sheet?.id
        let form: PlanForm = {
            var form = page
            form.token = session
            return form
        }()
        TogetherWebView(page: form, draftToken: session) { command in
            guard let request, model.sheet?.id == request, command["token"] == form.token else { return }
            switch command["action"] {
            case "cancel": model.dismissSheet()
            case "save": model.perform { try save(command); model.dismissSheet() }
            default: break
            }
        }.togetherSheetSize(width: 550, height: page.type == "task" ? 570 : 460)
    }
}

struct TaskEditorView: View {
    @ObservedObject var model: ApplicationModel
    let task: TodoTask?
    @StateObject private var draft: TaskEditorDraft

    init(model: ApplicationModel, task: TodoTask?) {
        self.model = model; self.task = task
        _draft = StateObject(wrappedValue: TaskEditorDraft(task: task, engine: model.engine))
    }
    var body: some View {
        let members = model.engine.snapshot.profiles.values.sorted { $0.userId.uuidString < $1.userId.uuidString }
            .map { ["value": $0.userId.uuidString, "label": $0.displayName] }
        let page = PlanForm(type: "task", values: draft.values, members: members, editing: task != nil,
                            scheduled: task?.visibleStatus(at: model.currentDate) == .scheduled)
        PlanEditor(model: model, page: page) { try draft.save($0, model: model) }
    }
}

struct NextTimeView: View {
    @ObservedObject var model: ApplicationModel
    let taskId: UUID
    @StateObject private var draft: TaskEditorDraft
    init(model: ApplicationModel, taskId: UUID) {
        self.model = model; self.taskId = taskId
        _draft = StateObject(wrappedValue: TaskEditorDraft(task: nil, engine: model.engine))
    }
    var body: some View {
        PlanEditor(model: model, page: PlanForm(type: "next", values: draft.values)) { form in
            guard let next = draft.date(form["date"]), next >= model.engine.dateProvider.now() else {
                throw TogetherError.invalid(Copy.text("copy.guidance.01b9bfedf5b1"))
            }
            try model.engine.setNextTime(taskId, date: next)
        }
    }
}
