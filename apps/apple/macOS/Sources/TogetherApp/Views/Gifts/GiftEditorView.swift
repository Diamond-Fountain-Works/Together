import SwiftUI
import TogetherCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct GiftEditorView: View {
    @ObservedObject var model: ApplicationModel
    var replyTo: UUID?
    var body: some View {
        GiftComposerView(model: model, replyTo: replyTo) { model.dismissSheet() }
            .togetherSheetSize(width: 570, height: 560)
    }
}
struct GiftComposerView: View {
    @ObservedObject var model: ApplicationModel
    var replyTo: UUID?
    var setup = false
    var onFinish: () -> Void
    @State private var draft = LoveGiftDraft()
    @StateObject private var recorder = VoiceRecorder()
    @State private var busy = false
    @State private var sent = false
    @State private var saveError: String?
    private var used: Bool { model.engine.hasSentGift(on: model.currentDate) }
    private var partnerRole: RelationshipLabel { model.engine.partnerProfile?.role ?? .unknown }
    @State private var session = UUID().uuidString
    @State private var loaded = false
    private var invalid: Bool { draft.text.count > LoveGiftDraft.maximumCharacters || draft.text.utf8.count > 16_000 }

    private struct Page: Encodable {
        let kind = "giftEditor", title = Copy.text("copy.emotional.acd76b74d637")
        let hint = Copy.text("copy.status.2c30c0227788")
        let photo = Copy.text("copy.action.5edc672292ef"), audio = Copy.text("copy.action.4b5e4c962305")
        let record = Copy.text("copy.action.e37fc2d39902"), stop = Copy.text("copy.action.dcf59b082865")
        let pause = Copy.text("copy.action.8d12fc0d4eb2"), resume = Copy.text("copy.action.7c9691192f1b")
        let discard = Copy.text("copy.action.2cd0f3be8738")
        let token, text, prompt, counter, guidance, close, save: String
        let status, error: String?
        let busy, recording, paused, hasMedia, canSend, invalid: Bool
    }

    private var page: Page {
        let paired = model.engine.context.peer != nil
        return Page(token: session, text: draft.text, prompt: LoveCopy.prompt(partner: partnerRole),
            counter: Copy.format("copy.status.2afb58834f9b", String(draft.text.count)),
            guidance: Copy.format("copy.guidance.c17ea66392d2", model.engine.sharedSpace.timeZoneIdentifier),
            close: Copy.text(setup ? "copy.action.1e157fdf0388" : "copy.action.3fd47edce45b"),
            save: Copy.text(paired ? "copy.emotional.1a1a433b6d1e" : "copy.action.14e50ef4f212"),
            status: !paired ? Copy.text("copy.emotional.3ceeec638ae6") : used ? Copy.text("copy.emotional.a75b098be556") : nil,
            error: invalid ? Copy.text("copy.error.0017db608c93") : recorder.error ?? saveError,
            busy: busy || recorder.starting, recording: recorder.recording, paused: recorder.paused,
            hasMedia: draft.audioAssetId != nil || draft.photoAssetId != nil, canSend: !sent && (!paired || !used), invalid: invalid)
    }

    var body: some View {
        VStack(spacing: 0) {
            if loaded {
                TogetherWebView(page: page, perform: handle)
                if page.hasMedia {
                    ScrollView { previews.padding(.horizontal, 20) }.frame(maxHeight: 150)
                }
            } else { ProgressView() }
        }
        .onAppear {
            guard !loaded else { return }
            draft = (try? model.engine.draft()) ?? LoveGiftDraft()
            if let replyTo { draft.replyToGiftId = replyTo }
            loaded = true
        }
        .onChange(of: draft) { value in
            guard !sent, !invalid else { return }
            do { try model.engine.saveDraft(value); saveError = nil } catch { saveError = Copy.userError(error) }
        }
        .onDisappear { recorder.discard() }
    }

    private func handle(_ command: TogetherWebView.Command) {
        guard !sent, command["token"] == session, let action = command["action"] else { return }
        if action == "text" { draft.text = command["value"] ?? ""; return }
        guard !busy, !recorder.starting else { return }
        if action == "close" {
            if recorder.recording {
                if let url = recorder.stop() { attach(url, type: .audio, temporary: true, closeAfterSave: true) }
            } else { saveAndFinish() }
            return
        }
        switch action {
        case "photo" where !recorder.recording: importAttachment(.photo)
        case "audio" where !recorder.recording: importAttachment(.audio)
        case "record" where !recorder.recording: Task { await recorder.start() }
        case "pause" where recorder.recording: recorder.togglePause()
        case "stop" where recorder.recording:
            if let url = recorder.stop() { attach(url, type: .audio, temporary: true) }
        case "discard": recorder.discard()
        case "send" where !recorder.recording && page.canSend:
            guard command["value"] == draft.text, draft.hasContent, !invalid else { return }
            send()
        default: break
        }
    }

    private var previews: some View {
        VStack {
            if let id = draft.audioAssetId, let asset = model.engine.mediaAsset(id) {
                HStack { Text(asset.originalFilename).font(.caption).lineLimit(1); Spacer(); TogetherIconButton(Copy.text("copy.action.b7e6276e7f9a"), systemImage: TogetherSymbols.name("xmark.circle")) { removeAttachment(.audio) }.labelStyle(.iconOnly) }
                AudioPlayerView(url: model.engine.mediaStore.originalURL(asset))
            }
            if let id = draft.photoAssetId, let asset = model.engine.mediaAsset(id) {
                HStack(alignment: .top) {
                    MediaPhotoView(engine: model.engine, asset: asset).frame(maxHeight: 155)
                    TogetherIconButton(Copy.text("copy.action.be99f82cf39f"), systemImage: TogetherSymbols.name("xmark.circle")) { removeAttachment(.photo) }.labelStyle(.iconOnly)
                }
            }
        }
    }
    private func importAttachment(_ type: MediaType) {
        Task { @MainActor in
            guard !busy, let url = await model.chooseMedia(type) else { return }
            attach(url, type: type)
        }
    }
    private func attach(_ url: URL, type: MediaType, temporary: Bool = false, closeAfterSave: Bool = false) {
        busy = true
        Task { @MainActor in
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() }; TogetherFilePanels.releaseSelection(url); if temporary { try? FileManager.default.removeItem(at: url) }; busy = false }
            do {
                let asset = try await model.engine.importMedia(from: url, type: type)
                if type == .audio { draft.audioAssetId = asset.id } else { draft.photoAssetId = asset.id }
                try model.engine.saveDraft(draft)
                if closeAfterSave { onFinish() }
            } catch { saveError = Copy.userError(error) }
        }
    }
    private func saveAndFinish() { do { try model.engine.saveDraft(draft); onFinish() } catch { saveError = Copy.userError(error) } }
    private func removeAttachment(_ type: MediaType) {
        let id = type == .audio ? draft.audioAssetId : draft.photoAssetId
        if type == .audio { draft.audioAssetId = nil } else { draft.photoAssetId = nil }
        do { try model.engine.saveDraft(draft); if let id { try model.engine.discardUnpublishedMedia(id) } }
        catch { saveError = Copy.userError(error) }
    }
    private func send() {
        guard !sent else { return }
        if model.engine.context.peer == nil { saveAndFinish(); return }
        do { _ = try model.engine.sendGift(draft); sent = true; model.lovePulse += 1; onFinish() }
        catch { saveError = Copy.userError(error) }
    }
}

struct MediaPhotoView: View {
    @ObservedObject var engine: ReplicaEngine
    let asset: MediaAsset
    @State private var preview: TogetherPlatformImage?
    @State private var previewAssetId: UUID?
    @State private var error: String?
    var body: some View {
        Group {
            if let preview, previewAssetId == asset.id {
                Button { TogetherPlatform.openOriginal(engine.mediaStore.originalURL(asset)) } label: { Image(togetherImage: preview).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12)) }.buttonStyle(.plain).help(Copy.text("copy.status.74f95c4c0298"))
            } else if let error { Text(error).font(.caption).foregroundColor(.orange) }
            else { ProgressView(Copy.text("status.media.preview")) }
        }.togetherTask(id: asset.id) {
            do {
                let store = engine.mediaStore
                let url = try await Task.detached { try store.thumbnail(asset) }.value
                guard !Task.isCancelled else { return }
                preview = TogetherPlatform.image(at: url); previewAssetId = asset.id
            }
            catch { self.error = Copy.userError(error) }
        }
    }
}
