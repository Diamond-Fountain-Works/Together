import SwiftUI
import TogetherCore

@MainActor struct WishesView {
    let model: ApplicationModel
    private var index: WorkspaceIndex { model.engine.workspace }

    private struct Page: Encodable {
        let kind = "wishes"
        let heading = Copy.text("nav.wishes")
        let paired: Bool
        let directions, rows: [[String: String]]
        let conflicts: [String]
        let anchor: String?
    }

    var screen: TogetherWebView {
        let members = model.engine.sharedSpace.memberIds
        let paired = model.engine.context.peer != nil
        let directions = paired ? members.compactMap { left in
            members.first { $0 != left }.map { direction(left, $0) }
        } : []
        let rows = index.grants.map { grant in
            let balance = index.balance(for: grant.id)
            return ["id": grant.id.uuidString, "date": grant.grantedOn.iso,
                    "title": Copy.format("plans.grant.quantity", String(grant.quantity)),
                    "names": names(grant.fulfillerId, grant.beneficiaryId),
                    "balance": Copy.format("plans.grant.balance", String(balance.fulfilled), String(balance.remaining))]
        }
        let page = Page(paired: paired, directions: directions, rows: rows,
            conflicts: model.engine.snapshot.conflicts.map { Copy.domainMessage($0.reason) }, anchor: model.grantScrollAnchor)
        return TogetherWebView(page: page) { command in
            guard model.sheet == nil else { return }
            switch command["action"] {
            case "create" where model.engine.context.peer != nil: model.show(.grant)
            case "connect": model.section = .connection
            case "grant":
                guard let id = UUID(uuidString: command["value"] ?? ""), let grant = model.engine.snapshot.grants[id] else { return }
                model.grantScrollAnchor = grant.grantedOn.iso
                model.show(.grantDetail(id))
            default: break
            }
        }
    }

    private func names(_ left: UUID, _ right: UUID) -> String {
        Copy.format("copy.guidance.3e122095ba88", model.name(left), model.name(right))
    }

    private func direction(_ left: UUID, _ right: UUID) -> [String: String] {
        var total = 0, fulfilled = 0
        for grant in index.grants where grant.fulfillerId == left && grant.beneficiaryId == right {
            let balance = index.balance(for: grant.id)
            total += balance.total
            fulfilled += balance.fulfilled
        }
        func role(_ id: UUID) -> String { model.engine.snapshot.profiles[id]?.role.displayName ?? model.name(id) }
        func count(_ n: Int) -> String { Copy.format("copy.status.ee17b0047b75", String(n)) }
        return ["title": Copy.format("copy.guidance.3e122095ba88", role(left), role(right)),
                "names": names(left, right), "total": count(total), "fulfilled": count(fulfilled), "remaining": count(total - fulfilled)]
    }
}
