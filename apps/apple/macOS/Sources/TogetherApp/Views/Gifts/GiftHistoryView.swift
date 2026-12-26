import SwiftUI
import TogetherCore

struct GiftHistoryView: View {
    @ObservedObject var model: ApplicationModel
    private struct Row: Encodable {
        let id, title, date, detail, open: String
        let status, remove: String?
        let disabled: Bool
    }
    private struct Page: Encodable {
        let kind = "giftHistory", title = Copy.text("copy.action.1555373b2da2")
        let empty = Copy.text("copy.empty_state.bea225cddc76")
        let warning = Copy.text("copy.guidance.244e9103eea5"), remove = Copy.text("copy.action.8719fc9a0abf")
        let rows: [Row]
    }
    var body: some View {
        let request = model.sheet?.id
        let engine = model.engine
        let owner = engine.identity.descriptor.userId
        let gifts = engine.snapshot.gifts.values.filter { $0.isEffective && $0.deletedAt == nil }.sorted { $0.sentAt > $1.sentAt }
        let rows = gifts.map { gift in
            let ready = engine.giftReady(gift), own = gift.senderId == owner
            return Row(id: gift.id.uuidString,
                title: engine.snapshot.profiles[gift.senderId]?.displayName ?? Copy.text("copy.status.034fc48ba584"),
                date: Copy.date(gift.sentAt, includeTime: true), detail: summary(gift),
                open: Copy.text(ready ? "copy.action.db8db0530432" : "copy.action.3f4d60ed6945"),
                status: own ? engine.deliveryState(gift).displayName : nil,
                remove: own ? Copy.text("copy.action.926a50b98ece") : nil, disabled: !ready && !model.isOnline)
        }
        TogetherWebView(page: Page(rows: rows)) { command in
            guard let request, model.sheet?.id == request else { return }
            if command["action"] == "close" { model.dismissSheet(); return }
            guard let id = UUID(uuidString: command["value"] ?? ""), let gift = engine.snapshot.gifts[id],
                  gift.isEffective, gift.deletedAt == nil else { return }
            if command["action"] == "delete", gift.senderId == owner {
                model.perform { try engine.deleteGift(id) }
            } else if command["action"] == "open" {
                if engine.giftReady(gift) { model.replaceSheet(.giftReveal([id], false)) }
                else if model.isOnline { model.synchronize() }
            }
        }.togetherSheetSize(width: 640, height: 580)
    }
    private func summary(_ gift: DailyLoveGift) -> String {
        if gift.senderId != model.engine.identity.descriptor.userId,
           model.engine.presentation(gift.id).openedAt == nil {
            return Copy.text("copy.status.a0a4c71b52cc")
        }
        return gift.textContent ?? (gift.audioAssetId != nil ? Copy.text("copy.status.17441747251a") : Copy.text("copy.status.57dc4c554054"))
    }
}
