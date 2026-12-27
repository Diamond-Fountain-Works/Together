import SwiftUI
import TogetherCore

struct GiftRevealView: View {
    @ObservedObject var model: ApplicationModel
    let giftIds: [UUID]
    var automatic: Bool = false
    @State private var index = 0
    @State private var portrait: (sender: UUID, image: String?)?
    @State private var openedID: UUID?
    private var opened: Bool { openedID != nil && openedID == gift?.id }
    @TogetherMotionPreference private var reduceMotion
    private var gifts: [DailyLoveGift] {
        giftIds.compactMap { model.engine.snapshot.gifts[$0] }.filter {
            $0.deletedAt == nil && $0.isEffective && model.engine.giftReady($0) && ($0.senderId == model.engine.identity.descriptor.userId || model.engine.validReceivedGift($0))
        }
    }
    private var gift: DailyLoveGift? { gifts.indices.contains(index) ? gifts[index] : gifts.first }
    var body: some View {
        VStack(spacing: 0) {
            let title = gifts.count > 1 ? Copy.format("copy.emotional.07940efad8c3", String(gifts.count)) : Copy.text("copy.emotional.c35685beea5a")
            if let gift, !opened {
                TogetherWebView(page: ["kind": "sealedGift", "title": title, "id": gift.id.uuidString,
                    "intro": LoveCopy.introduction(sender: role(gift)), "open": Copy.text("copy.emotional.0fe0176cc04d")]) { command in
                    guard case .giftReveal = model.sheet, command["value"] == gift.id.uuidString,
                          self.gift?.id == gift.id, !opened else { return }
                    if command["action"] == "close" { close() }
                    if command["action"] == "open" {
                        model.perform {
                            try model.engine.markGiftOpened(gift.id)
                            withAnimation(TogetherTheme.motion(reduceMotion)) { openedID = gift.id }
                        }
                    }
                }.id(gift.id).togetherSheetSize(width: 660, height: 510)
            } else if let gift {
                TogetherWebView(page: letter(gift)) { command in
                    guard case .giftReveal = model.sheet, openedID == gift.id, self.gift?.id == gift.id,
                          command["token"] == gift.id.uuidString else { return }
                    switch command["action"] {
                    case "close": close()
                    case "previous" where index > 0: change(-1)
                    case "next" where index + 1 < gifts.count: change(1)
                    case "reply" where gift.recipientId == model.engine.identity.descriptor.userId: model.reply(to: gift.id)
                    default: break
                    }
                }.id("opened-" + gift.id.uuidString)
                .togetherTask(id: gift.id) {
                    let image = await model.avatarPreview(model.engine.snapshot.profiles[gift.senderId])
                    if !Task.isCancelled { portrait = (gift.senderId, image) }
                }
                if gift.audioAssetId != nil || gift.photoAssetId != nil {
                    ScrollView { GiftMediaView(model: model, gift: gift).padding(.horizontal, 24) }.frame(maxHeight: 200)
                }
            } else {
                TogetherEmptyState(Copy.text("copy.empty_state.7ff1ed89807d"), systemImage: TogetherSymbols.name("envelope"))
                Button(Copy.text("copy.action.3fd47edce45b")) { close() }.togetherPadding(24)
            }
        }
        .togetherSheetSize(width: 660, height: 510)
        .onAppear {
            model.giftRevealDidAppear(automatic: automatic)
            if automatic { for gift in gifts { model.perform { try model.engine.markGiftPresented(gift.id, automatic: true) } } }
        }
    }
    private struct Letter: Encodable {
        let kind = "openedGift", received = Copy.text("copy.emotional.b26ee65bfb3b")
        let close = Copy.text("copy.action.3fd47edce45b")
        let previous = Copy.text("copy.action.d77339465930"), next = Copy.text("copy.action.eca2213cf87f")
        let token, title, sender, date, ending: String
        let avatar, text, reply, status, position: String?
        let first, last: Bool
    }
    private func letter(_ gift: DailyLoveGift) -> Letter {
        let incoming = gift.recipientId == model.engine.identity.descriptor.userId
        return Letter(token: gift.id.uuidString, title: LoveCopy.title(sender: role(gift), hasText: gift.hasText),
            sender: model.engine.snapshot.profiles[gift.senderId]?.displayName ?? Copy.text("copy.status.034fc48ba584"),
            date: Copy.date(gift.sentAt, includeTime: true), ending: LoveCopy.ending(sender: role(gift)),
            avatar: portrait?.sender == gift.senderId ? portrait?.image : nil,
            text: gift.hasText ? gift.textContent : nil, reply: incoming ? Copy.text("copy.emotional.8bd6be42784c") : nil,
            status: incoming && model.engine.hasSentGift(on: model.currentDate) ? Copy.text("copy.emotional.13049016bf03") : nil,
            position: gifts.count > 1 ? Copy.format("copy.guidance.f7fe73b265ee",String(index + 1),String(gifts.count)) : nil,
            first: index == 0, last: index >= gifts.count - 1)
    }
    private func role(_ gift: DailyLoveGift) -> RelationshipLabel { model.engine.snapshot.profiles[gift.senderId]?.role ?? .unknown }
    private func close() { withAnimation(TogetherTheme.motion(reduceMotion)) { model.dismissSheet() } }
    private func change(_ offset: Int) { withAnimation(TogetherTheme.motion(reduceMotion)) { index += offset; openedID = nil } }
}

private struct GiftMediaView: View {
    @ObservedObject var model: ApplicationModel
    let gift: DailyLoveGift
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let id = gift.audioAssetId, let asset = model.engine.snapshot.mediaAssets[id] {
                Text(Copy.text("copy.emotional.c6b12f8ce310")).font(.callout).foregroundColor(.secondary)
                AudioPlayerView(url: model.engine.mediaStore.originalURL(asset))
            }
            if let id = gift.photoAssetId, let asset = model.engine.snapshot.mediaAssets[id] {
                Text(Copy.text("copy.emotional.99e20304bca5")).font(.callout).foregroundColor(.secondary)
                MediaPhotoView(engine: model.engine, asset: asset).frame(maxHeight: 320)
                TogetherIconButton(Copy.text("copy.action.3b1ccae783f1"), systemImage: TogetherSymbols.name("square.and.arrow.down")) { model.savePhoto(asset) }
                    .disabled(!model.engine.mediaStore.hasVerified(asset)).accessibilityIdentifier("gift.savePhoto")
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
