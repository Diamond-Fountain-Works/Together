import SwiftUI
import TogetherCore

struct InitialSetupView: View {
    @ObservedObject var model: ApplicationModel
    @State private var step = 1
    @State private var role: RelationshipLabel?
    @State private var name = ""
    @State private var cropShown = false
    @State private var preview: String?

    private struct Profile: Encodable {
        let kind = "setupProfile", title = Copy.text("setup.title.profile")
        let name, guidance: String
        let avatar: String?
        let importing, canCrop: Bool
    }

    var body: some View {
        Group {
            switch step {
            case 1:
                TogetherWebView(selected: role) { selected in
                    guard step == 1 else { return }
                    model.perform {
                        try model.engine.setProfile(name: model.engine.ownProfile?.displayName ?? Copy.text("status.profile.self"), label: selected)
                        role = selected
                        step = 2
                    }
                }.togetherSheetSize(width: 620, height: 468)
            case 2:
                let own = model.engine.ownProfile
                TogetherWebView(page: Profile(name: name,
                    guidance: LoveCopy.avatarPrompt(partner: model.engine.partnerProfile?.role ?? .unknown),
                    avatar: preview ?? own?.avatarData?.base64EncodedString(),
                    importing: model.importingMedia, canCrop: own?.avatarAssetId != nil), perform: profileAction)
                    .togetherSheetSize(width: 620, height: 500)
                    .togetherTask(id: own?.updatedAt) {
                        let image = await model.avatarPreview(own)
                        if !Task.isCancelled { preview = image }
                    }
            case 3:
                ConnectionView(model: model).screen.duringSetup(paired: model.engine.context.peer != nil) { next in
                    guard step == 3 else { return }
                    step = next ? 4 : 2
                }.togetherSheetSize(width: 620, height: 580)
            default:
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        Text(Copy.text("copy.emotional.acd76b74d637")).font(.title2.weight(.semibold))
                        GiftComposerView(model: model, setup: true) { model.finishSetup() }
                    }.togetherPadding(32)
                }.togetherSheetSize(width: 620, height: 580)
            }
        }
        .onAppear {
            let existing = model.engine.ownProfile?.displayName ?? ""
            if name.isEmpty && existing != Copy.text("status.profile.self") { name = existing }
        }
        .sheet(isPresented: $cropShown) { AvatarCropView(model: model) { cropShown = false } }
    }

    private func profileAction(_ command: TogetherWebView.Command) {
        guard step == 2, !cropShown else { return }
        let value = command["value"] ?? ""
        switch command["action"] {
        case "back" where !model.importingMedia: name = value; step = 1
        case "avatar" where !model.importingMedia: model.importAvatar(showCrop: false)
        case "crop" where !model.importingMedia:
            if let id = model.engine.ownProfile?.avatarAssetId, let asset = model.engine.snapshot.mediaAssets[id] {
                model.cropAsset = asset
                cropShown = true
            }
        case "continue" where !model.importingMedia:
            guard let role, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, value.count <= 80 else { return }
            model.perform {
                try model.engine.setProfile(name: value, label: role)
                name = value
                step = 3
            }
        default: break
        }
    }
}
