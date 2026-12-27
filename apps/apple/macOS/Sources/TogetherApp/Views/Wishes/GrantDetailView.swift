import SwiftUI
import TogetherCore

struct GrantDetailView: View {
    @ObservedObject var model: ApplicationModel
    let grantId: UUID
    private var user: UUID { model.engine.identity.descriptor.userId }
    private struct Page: Encodable {
        let kind = "grantDetail"
        var date, title, notes, balance: String?
        var adjust = false, add = false
        var adjustments: [String] = []
        var wishes: [[String: String]] = []
    }
    var body: some View {
        TogetherWebView(page: details, perform: handle).togetherSheetSize(width: 620, height: 620)
    }

    private var details: Page {
        let snapshot = model.engine.snapshot
        guard let grant = snapshot.grants[grantId] else { return Page() }
        let balance = model.engine.workspace.balance(for: grantId)
        let title = Copy.format("copy.guidance.4b7a5cfdcc8b", model.name(grant.fulfillerId), model.name(grant.beneficiaryId), String(grant.quantity))
        let summary = Copy.format("copy.guidance.11c84b5da239", String(balance.total), String(balance.fulfilled), String(balance.remaining), String(balance.availableToDefine))
        var page = Page(date: grant.grantedOn.display, title: title, notes: grant.notes, balance: summary,
            adjust: grant.createdBy == user, add: grant.beneficiaryId == user && balance.availableToDefine > 0)
        page.adjustments = snapshot.adjustments.filter { $0.grantId == grantId }.map {
            Copy.format("copy.guidance.fc1abea23df7", $0.delta > 0 ? "+" : "", String($0.delta), $0.notes, $0.isEffective ? "" : Copy.text("wish.adjustment.conflict"))
        }
        page.wishes = snapshot.wishes.values.filter { $0.grantId == grantId }.sorted { $0.createdAt < $1.createdAt }.map { wish in
            var action = ""
            if wish.status == .open && wish.fulfillerId == user { action = "request" }
            if wish.status == .completionRequested && wish.beneficiaryId == user { action = "review" }
            return ["id": wish.id.uuidString, "title": wish.title, "notes": wish.description, "status": status(wish),
                    "action": action, "date": wish.fulfilledAt.map { Copy.date($0) } ?? ""]
        }
        return page
    }

    private func handle(_ command: TogetherWebView.Command) {
        guard model.sheet?.id == AppSheet.grantDetail(grantId).id else { return }
        if command["action"] == "close" { model.dismissSheet(); return }
        guard let grant = model.engine.snapshot.grants[grantId] else { return }
        switch command["action"] {
        case "adjust" where grant.createdBy == user: model.replaceSheet(.adjustment(grantId))
        case "wish" where grant.beneficiaryId == user && model.engine.workspace.balance(for: grantId).availableToDefine > 0:
            model.replaceSheet(.wish(grantId))
        default:
            guard let id = UUID(uuidString: command["value"] ?? ""), let wish = model.engine.snapshot.wishes[id],
                  wish.grantId == grantId else { return }
            if command["action"] == "request", wish.status == .open, wish.fulfillerId == user {
                model.perform { try model.engine.requestFulfillment(id) }
            } else if wish.status == .completionRequested, wish.beneficiaryId == user {
                if command["action"] == "confirm" { model.perform { try model.engine.confirmFulfillment(id) } }
                if command["action"] == "reject" { model.perform { try model.engine.rejectFulfillment(id) } }
            }
        }
    }

    private func status(_ wish: WishItem) -> String {
        switch wish.status {
        case .open: Copy.text("status.wish.open")
        case .completionRequested: Copy.text("status.wish.requested")
        case .fulfilled: Copy.text("status.wish.fulfilled")
        case .conflict: wish.conflictReason ?? Copy.text("status.wish.conflict")
        }
    }
}
