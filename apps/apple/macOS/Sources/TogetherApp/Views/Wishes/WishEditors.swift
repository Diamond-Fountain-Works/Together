import SwiftUI
import TogetherCore

struct GrantEditorView: View {
    @ObservedObject var model: ApplicationModel
    var body: some View {
        let members = model.engine.sharedSpace.memberIds
        let values = ["assigned": model.engine.identity.descriptor.userId.uuidString, "quantity": "1",
                      "date": CivilDate(model.currentDate).iso, "notes": ""]
        let page = PlanForm(type: "grant", values: values, members: members.map { ["value": $0.uuidString, "label": model.name($0)] })
        PlanEditor(model: model, page: page) { form in
            guard let left = UUID(uuidString: form["assigned"] ?? ""), members.contains(left),
                  let right = members.first(where: { $0 != left }),
                  let quantity = Int(form["quantity"] ?? ""), (1...1000).contains(quantity),
                  let day = CivilDate(iso: form["date"] ?? ""), day.isValid
            else { throw TogetherError.invalid(Copy.text("copy.error.f542f9884467")) }
            try model.engine.grant(fulfiller: left, beneficiary: right, quantity: quantity, date: day, notes: form["notes"] ?? "")
        }
    }
}

struct WishEditorView: View {
    @ObservedObject var model: ApplicationModel
    let grantId: UUID
    var body: some View {
        PlanEditor(model: model, page: PlanForm(type: "wish", values: ["title": "", "notes": ""])) { form in
            try model.engine.createWish(grantId: grantId, title: form["title"] ?? "", description: form["notes"] ?? "")
        }
    }
}

struct GrantAdjustmentView: View {
    @ObservedObject var model: ApplicationModel
    let grantId: UUID
    var body: some View {
        PlanEditor(model: model, page: PlanForm(type: "adjust", values: ["quantity": "1", "notes": ""])) { form in
            guard let delta = Int(form["quantity"] ?? ""), (-1000...1000).contains(delta), delta != 0,
                  let notes = form["notes"], !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw TogetherError.invalid(Copy.text("copy.guidance.cb63ca2a4003")) }
            try model.engine.adjustGrant(grantId, delta: delta, notes: notes)
        }
    }
}
