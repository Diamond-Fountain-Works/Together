#if TOGETHER_NATIVE_TRANSPORT || TOGETHER_NATIVE_P2P_QA
import SwiftUI
import TogetherCore
import TogetherP2P

@MainActor struct NativeConnectionView {
    let model: ApplicationModel
    let network: NativeAppPeerService

    private struct Page: Encodable {
        let kind = "connection"
        let state: String
        let online, busy, recovery, invited: Bool
        let partner, expires, error, verification, path: String?
        let name, fingerprint, persistence: String
        let transfers: [TransferRow]
    }

    var screen: TogetherWebView {
        let selected = network.paths.filter(\.selected)
        let path = selected.contains(where: \.direct) ? "native.path.direct" :
            selected.contains(where: \.relayed) ? "native.path.relay" : nil
        let page = Page(state: network.state.displayName, online: network.isOnline, busy: network.busy,
            recovery: network.needsRecovery, invited: network.invitationCode != nil,
            partner: model.engine.context.peer.map { model.name($0.userId) },
            expires: network.invitationExpiresAt.map { Copy.time($0) }, error: network.localizedErrorMessage,
            verification: network.verificationCode, path: path.map { Copy.text($0) },
            name: network.remoteName, fingerprint: network.remoteFingerprint,
            persistence: Copy.text(network.latestOperationProgress?.partnerHasPersisted == true ? "native.sync.remotePersisted" : "native.sync.pending"),
            transfers: TransferRow.rows(model.engine))
        return TogetherWebView(page: page, perform: handle)
    }

    private func handle(_ command: TogetherWebView.Command) {
        let value = command["value"] ?? ""
        if let code = network.verificationCode {
            guard code == value, command["fingerprint"] == network.remoteFingerprint else { return }
            switch command["action"] {
            case "cancel": network.disconnect()
            case "verify" where command["verified"] == "true": network.confirmPairing(verified: true)
            default: break
            }
        } else if model.engine.context.peer == nil {
            switch command["action"] {
            case "invite" where !network.busy: network.createInvitation()
            case "copy": if let code = network.invitationCode { TogetherPlatform.copy(code) }
            case "cancelInvite" where network.invitationCode != nil: network.disconnect()
            case "join" where !network.busy && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
                network.joinInvitation(value)
            default: break
            }
        } else {
            switch command["action"] {
            case "reconnect" where !network.needsRecovery: network.reconnect()
            case "sync" where network.isOnline: network.synchronize()
            case "disconnect" where network.isOnline: network.disconnect()
            default: break
            }
        }
    }
}
#endif
