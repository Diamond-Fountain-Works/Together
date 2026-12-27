import SwiftUI
import TogetherCore

/// A stable representable keeps the same offline document alive between sections.
struct WorkspaceHost: View {
    @ObservedObject var model: ApplicationModel
    private var settings: Bool { model.section == .settings }
    @State private var connected = false
    @AppStorage("appearance") private var appearance = "system"
    @State private var previews: [UUID: String] = [:]

    private struct Person: Encodable {
        let name, role, status: String
        let online, placeholder: Bool
        let avatar: String?
    }

    private struct Page: Encodable {
        let kind: String
        let people: [Person]
        var counts: [String: Int] = [:]
        var upcoming: [[String: String]] = []
        var recent: [String: String]?
        var warning, appearance, version: String?
        var canRemove = false
        var importing = false
    }

    var body: some View {
        let own = model.engine.ownProfile, partner = model.engine.partnerProfile
        return screen.navigation(model)
        #if DEBUG && os(macOS)
        .background(Group { if model.section == .finances { FixtureFinanceCaptureAnchor() } })
        #endif
        .onChange(of: model.taskFilter) { _ in model.noteUserInteraction() }
        .onChange(of: model.network.pairedFeedback) { _ in
            connected = true
            Task { @MainActor in try? await Task.sleep(nanoseconds: 2_000_000_000); connected = false }
        }
        .togetherTask(id: [own, partner].map { profile in
            let id = profile?.avatarAssetId
            return "\(id?.uuidString ?? ""):\(profile?.updatedAt.timeIntervalSince1970 ?? 0):\(id.flatMap { model.engine.mediaProgress[$0]?.status.rawValue } ?? "")"
        }) {
            var images: [UUID: String] = [:]
            for profile in [own, partner].compactMap({ $0 }) {
                if let id = profile.avatarAssetId { images[id] = await model.avatarPreview(profile) }
            }
            if !Task.isCancelled { previews = images }
        }
    }

    private var screen: TogetherWebView {
        switch model.section {
        case .home, .settings:
            let people = [person(model.engine.ownProfile, own: true), person(model.engine.partnerProfile, own: false)]
            return TogetherWebView(page: page(people), perform: handle)
        case .plans, .wishes: return OurPlansView(model: model).screen
        case .finances: return OurFinancesView(model: model).screen
        case .connection: return ConnectionView(model: model, connected: connected).screen
        }
    }

    private func person(_ profile: UserProfile?, own: Bool) -> Person {
        let paired = model.engine.context.peer != nil
        let fallback = own ? "status.profile.self" : paired ? "status.profile.waitingSync" : "status.profile.waitingPartner"
        let online = own || model.partnerIsOnline
        let missing = paired ? "copy.status.710764256c01" : "copy.status.43461ae7bd32"
        let status = profile == nil ? missing : online ? "copy.status.0d21bd52022c" : "status.connection.offline"
        let preview = profile?.avatarAssetId.flatMap { previews[$0] } ?? profile?.avatarData?.base64EncodedString()
        return Person(name: profile?.displayName ?? Copy.text(fallback), role: profile?.role.rawValue ?? "unknown",
                      status: Copy.text(status), online: online, placeholder: profile == nil, avatar: preview)
    }

    private func page(_ people: [Person]) -> Page {
        if settings {
            let profile = model.engine.ownProfile
            return Page(kind: "settings", people: model.engine.partnerProfile == nil ? [people[0]] : people,
                appearance: appearance, version: Copy.format("copy.guidance.5e362a89fa84", model.version),
                canRemove: profile?.avatarData != nil || profile?.avatarAssetId != nil, importing: model.importingMedia)
        }
        let index = model.engine.workspace, upcoming = model.upcomingTasks
        let waitingForPartner = model.engine.context.peer == nil && model.engine.partnerProfile == nil
        var page = Page(kind: "home", people: waitingForPartner ? [people[0]] : people,
                        counts: ["pending": index.pending.count, "upcoming": upcoming.count, "wishes": index.remaining])
        page.upcoming = upcoming.prefix(3).map { task in
            ["id": task.id.uuidString, "title": task.title, "date": task.dueAt.map { Copy.date($0) } ?? ""]
        }
        if let grant = index.latest {
            page.recent = ["title": Copy.format("copy.guidance.3e122095ba88", model.name(grant.fulfillerId), model.name(grant.beneficiaryId)),
                           "date": grant.grantedOn.display, "amount": Copy.format("copy.status.ce04cf69d965", String(grant.quantity))]
        }
        let count = model.engine.snapshot.conflicts.count
        if count > 0 { page.warning = Copy.format("copy.guidance.2d4ab3c1d821", String(count)) }
        return page
    }

    private func handle(_ command: TogetherWebView.Command) {
        let value = command["value"] ?? ""
        if settings {
            switch command["action"] {
            case "avatar" where !model.importingMedia: model.importAvatar()
            case "remove" where !model.importingMedia: model.perform { try model.engine.setAvatar(assetId: nil) }
            case "save":
                guard let label = RelationshipLabel(rawValue: command["role"] ?? ""),
                      !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                model.perform { try model.engine.setProfile(name: value, label: label) }
            case "appearance" where ["system", "light", "dark"].contains(value): appearance = value
            default: break
            }
        } else {
            switch command["action"] {
            case "pending", "upcoming": model.openPlans(.tasks)
            case "wishes": model.openPlans(.wishes)
            case "task":
                if let id = UUID(uuidString: value), model.upcomingTasks.prefix(3).contains(where: { $0.id == id }) {
                    model.show(.task(id))
                }
            default: break
            }
        }
    }
}

extension ApplicationModel {
    func avatarPreview(_ profile: UserProfile?) async -> String? {
        guard let profile, let id = profile.avatarAssetId, let asset = engine.snapshot.mediaAssets[id] else { return nil }
        let store = engine.mediaStore
        return await Task.detached {
            guard let url = try? store.thumbnail(asset, crop: profile.avatarCrop) else { return nil }
            return try? Data(contentsOf: url).base64EncodedString()
        }.value
    }
}
