import SwiftUI
import TogetherCore

struct DeviceManagementView: View {
    @ObservedObject var model: ApplicationModel
    @StateObject private var manager: DeviceEnrollmentModel
    @State private var session = UUID().uuidString
    init(model: ApplicationModel) { self.model = model; _manager = StateObject(wrappedValue: DeviceEnrollmentModel(model: model)) }

    private struct Item: Encodable {
        let id, label, type: String
        let checked, disabled: Bool
    }
    private struct Page: Encodable {
        let kind = "devices", title = Copy.text("device.title"), close = Copy.text("copy.action.f867f3417859")
        let token, name: String
        let busy: Bool
        let status, error: String?
        var devices: [[String:String]] = []
        var items: [Item] = []
    }

    private func device(_ descriptor: DeviceDescriptor, revoked: Bool) -> [String:String] {
        let own = descriptor.deviceId == model.engine.identity.descriptor.deviceId
        let online = model.network.multiDeviceService?.connectedDevices.contains(descriptor.deviceId) ?? (model.engine.peer?.descriptor.deviceId == descriptor.deviceId && model.partnerIsOnline)
        let status = revoked ? "device.status.revoked" : own ? "device.status.thisDevice" : online ? "device.status.online" : "device.status.offline"
        var row = ["id":descriptor.deviceId.uuidString,"name":descriptor.displayName,"status":Copy.text(status),"fingerprint":descriptor.fingerprint]
        row["owner"] = model.engine.snapshot.profiles[descriptor.userId]?.displayName
        return row
    }

    private func canRevoke(_ target: AuthorizedDevice) -> Bool {
        !model.usesNativeTransport && manager.isController && target.isActive &&
        target.descriptor.userId == model.engine.identity.descriptor.userId &&
        model.engine.context.authorization?.root(for: target.descriptor.userId)?.deviceId != target.id
    }

    private func screen() -> Page {
        var page = Page(token: session, name: manager.deviceName, busy: manager.busy, status: manager.status, error: manager.error)
        if manager.devices.isEmpty {
            page.devices.append(device(model.engine.identity.descriptor, revoked: false))
            if let peer = model.engine.peer { page.devices.append(device(peer.descriptor, revoked: false)) }
        } else {
            for entry in manager.devices {
                var row = device(entry.descriptor, revoked: !entry.isActive)
                if canRevoke(entry) { row["revoke"] = Copy.text("device.action.revoke") }
                page.devices.append(row)
            }
        }
        func add(_ id: String, _ key: String, _ type: String = "button", disabled: Bool = false, checked: Bool = false) {
            page.items.append(Item(id: "devices." + id, label: Copy.text(key), type: type, checked: checked, disabled: disabled))
        }
        func display(_ id: String, _ value: String?, _ type: String = "code") {
            guard let value else { return }
            page.items.append(Item(id: "devices." + id, label: value, type: type, checked: false, disabled: false))
        }
        if model.engine.usesReplication4 {
            add("historyState", model.completedSyncCount > 0 ? "device.status.historyReady" : "device.status.historyPending", "note")
        }
        if model.usesNativeTransport { return page }
        if model.engine.usesReplication4 {
            guard manager.isController else { add("controller","device.guidance.controller","note"); return page }
            add("add","device.action.add",disabled: manager.service == nil)
            add("importRequest","device.action.importRequest",disabled: manager.service == nil)
            if let offer = manager.offer, manager.request == nil {
                display("verificationCode",try? offer.verificationCode)
                add("offer","device.guidance.offer","note")
                display("expires",Copy.time(offer.body.expiresAt),"note")
                add("exportOffer","device.action.exportOffer")
            }
            if let request = manager.request {
                display("requestName",request.body.device.displayName,"note")
                display("verificationCode",try? request.verificationCode)
                display("fingerprint",request.body.device.fingerprint,"fingerprint")
                add("verifyRequest","device.guidance.checkRequest","check",checked: manager.verifiedRequest)
                add("authorize","device.action.authorize",disabled: !manager.verifiedRequest || manager.completion != nil)
                if manager.completion != nil { add("exportCompletion","device.action.exportCompletion") }
            }
        } else if model.engine.peer != nil {
            guard manager.hasLegacyRelay else { add("relay","device.guidance.relayMigration","note"); return page }
            add("migration.title","device.migration.title","note")
            add("migration.guidance","device.guidance.migration","note")
            add("migration.begin","device.action.exportMigration")
            add("migration.import","device.action.importMigration")
            if let exchange = manager.migration {
                display("verificationCode",try? exchange.verificationCode)
                add("migration.verify","device.guidance.checkMigration","check",checked: manager.verifiedMigration)
                add("migration.sign","device.action.signMigration",disabled: !manager.verifiedMigration)
                if exchange.genesis.signatures.count == 2 { add("migration.activate","device.action.activateMigration",disabled: !manager.verifiedMigration) }
            }
        } else if manager.canJoin {
            add("importOffer","device.action.importOffer")
            if let offer = manager.offer {
                display("verificationCode",try? offer.verificationCode)
                add("offerCheck","device.guidance.offerCheck","note")
                add("verifyOffer","device.guidance.checkOffer","check",checked: manager.verifiedOffer)
                add("name","device.field.name","name")
                add("exportRequest","device.action.exportRequest",disabled: !manager.verifiedOffer || manager.deviceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let request = manager.request {
                    display("requestCode",try? request.verificationCode)
                    display("fingerprint",request.body.device.fingerprint,"fingerprint")
                    add("importCompletion","device.action.importCompletion")
                }
                if manager.completion != nil {
                    add("verifyCompletion","device.guidance.checkCompletion","check",checked: manager.verifiedCompletion)
                    add("use","device.action.use",disabled: !manager.verifiedCompletion)
                }
            }
        } else { add("existing","device.error.existingData","note") }
        return page
    }

    private func handle(_ command: TogetherWebView.Command) {
        guard case .devices = model.sheet, command["token"] == session, !manager.busy,
              let action = command["action"], let value = command["value"] else { return }
        if action == "close" { model.dismissSheet(); return }
        if action == "revoke" {
            manager.revoking = manager.devices.first { $0.id.uuidString == value && canRevoke($0) }
            return
        }
        guard screen().items.contains(where: { $0.id == action && !$0.disabled }) else { return }
        switch action {
        case "devices.add": manager.createOffer()
        case "devices.importRequest": manager.importRequest()
        case "devices.exportOffer": manager.exportOfferAgain()
        case "devices.verifyRequest": manager.verifiedRequest = value == "true"
        case "devices.authorize": manager.approveRequest()
        case "devices.exportCompletion": manager.exportCompletionAgain()
        case "devices.importOffer": manager.importOffer()
        case "devices.verifyOffer": manager.verifiedOffer = value == "true"
        case "devices.name": manager.deviceName = value
        case "devices.exportRequest": manager.createRequest()
        case "devices.importCompletion": manager.importCompletion()
        case "devices.verifyCompletion": manager.verifiedCompletion = value == "true"
        case "devices.use": manager.useDevice()
        case "devices.migration.begin": manager.beginMigration()
        case "devices.migration.import": manager.importMigration()
        case "devices.migration.verify": manager.verifiedMigration = value == "true"
        case "devices.migration.sign": manager.signMigration()
        case "devices.migration.activate": manager.activateMigration()
        default: break
        }
    }

    var body: some View {
        let pendingDevice = manager.revoking
        TogetherWebView(page: screen(), perform: handle)
            .togetherSheetSize(width: 720, height: 650)
            .onChange(of: model.engine.changeNumber) { _ in manager.refresh() }
            .togetherConfirmation(Copy.text("device.action.revoke"),
                isPresented: Binding(get: { manager.revoking != nil }, set: { if !$0 { manager.revoking = nil } }),
                confirmationTitle: Copy.text("device.action.revoke"), message: Copy.text("device.guidance.revoke"), identifier: "devices.revoke.confirm") {
                    if let device = pendingDevice, canRevoke(device) { manager.revoke(device) }
                    manager.revoking = nil
                }
    }
}
