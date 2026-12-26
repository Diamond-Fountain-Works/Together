import SwiftUI
import TogetherCore

struct TransferRow: Encodable {
    let name, status: String
    let fraction: Double
    let error: String?
    @MainActor static func rows(_ engine: ReplicaEngine) -> [Self] {
        engine.mediaProgress.values.sorted { $0.assetId.uuidString < $1.assetId.uuidString }.map { progress in
            Self(name: engine.mediaAsset(progress.assetId)?.originalFilename ?? Copy.text("copy.status.c7225dbf105e"),
                 status: progress.status.displayName, fraction: progress.fraction,
                 error: progress.error.map { Copy.userErrorMessage($0) })
        }
    }
}

struct ConnectionView: View {
    @ObservedObject var model: ApplicationModel
    var connected = false
    var body: some View { screen }

    private struct Page: Encodable {
        let kind = "connection", relay = true
        let state: String
        let online, busy, recovery, canVerify, unavailable: Bool
        let partner, error, verification, name, fingerprint, invitation, expires, guidance, success: String?
        let transfers: [TransferRow]
        let conflicts: [String]
    }

    var screen: TogetherWebView {
        #if TOGETHER_NATIVE_TRANSPORT || TOGETHER_NATIVE_P2P_QA
        if let native = model.nativeNetwork { return NativeConnectionView(model: model, network: native).screen }
        #endif
        let service = model.network
        let proposal = service.proposal
        let paired = model.engine.context.peer != nil && !service.needsMigration
        let page = Page(state: service.state.displayName, online: service.isOnline, busy: service.busy,
            recovery: service.busy, canVerify: !service.busy, unavailable: !service.isConfigured,
            partner: paired ? model.engine.context.peer.map { model.name($0.userId) } : nil,
            error: service.errorMessage.map { Copy.userErrorMessage($0) }, verification: proposal?.verificationCode,
            name: proposal?.name, fingerprint: proposal?.fingerprint,
            invitation: paired ? nil : service.invitationCode, expires: service.invitationExpiresAt.map { Copy.time($0) },
            guidance: !service.isConfigured ? Copy.text("copy.guidance.4d93993d5b23") :
                service.needsMigration ? Copy.text("copy.guidance.0c2e0cb3cd53") : nil,
            success: connected ? Copy.text("copy.status.15a314eb8b4d") : nil,
            transfers: TransferRow.rows(model.engine), conflicts: model.engine.snapshot.conflicts.map { Copy.domainMessage($0.reason) })
        return TogetherWebView(page: page) { command in
            guard service.isConfigured else { return }
            let value = command["value"] ?? ""
            if let proposal = service.proposal {
                guard proposal.verificationCode == value, proposal.fingerprint == command["fingerprint"] else { return }
                if command["action"] == "cancel" { service.rejectPairing() }
                if command["action"] == "verify", command["verified"] == "true", !service.busy {
                    Task { @MainActor in
                        guard service.proposal?.verificationCode == value, service.proposal?.fingerprint == proposal.fingerprint else { return }
                        await service.confirmPairing()
                    }
                }
            } else if model.engine.context.peer == nil || service.needsMigration {
                switch command["action"] {
                case "invite" where !service.busy: Task { await service.createInvitation() }
                case "copy" where service.invitationCode == value: TogetherPlatform.copy(value)
                case "join" where !service.busy && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
                    Task { await service.joinInvitation(value) }
                default: break
                }
            } else if command["action"] == "sync", service.isOnline { service.synchronize() }
            else if command["action"] == "reconnect", !service.busy { service.reconnect() }
        }
    }
}
