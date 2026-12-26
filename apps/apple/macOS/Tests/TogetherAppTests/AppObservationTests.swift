import Foundation
import SwiftUI
import WebKit
import Combine
import Testing
import TogetherCore
@testable import TogetherApp

@Suite("Legacy-compatible application observation") @MainActor
struct AppObservationTests {
    @Test func nestedLegacyRepositoryChangeRefreshesTheExistingWorkspace() throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        var invalidations = 0
        let token = model.objectWillChange.sink { invalidations += 1 }
        defer { token.cancel() }
        let oldDevice = model.engine.identity.descriptor.deviceId
        let id = try model.engine.createTask(title: "Synthetic observation task")
        #expect(invalidations > 0)
        #expect(model.pendingTasks.contains { $0.id == id })
        #expect(model.engine.identity.descriptor.deviceId == oldDevice)
        #expect(model.engine.repository.backendKind == .legacySQLite)
        #expect(try model.engine.repository.allOperations().contains { $0.operation.entityId == id })
    }
    @Test func unconfiguredPairingFailureRefreshesDerivedConnectionStateWithoutHTTP() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        var invalidations = 0
        let token = model.objectWillChange.sink { invalidations += 1 }
        defer { token.cancel() }
        #expect(!model.network.isConfigured)
        await model.network.createInvitation()
        #expect(invalidations > 0)
        #expect(model.connectionState == .error)
        #expect(!model.isOnline)
        #expect(model.network.errorMessage != nil)
        #expect(model.network.invitationCode == nil)
    }
    @Test func sceneFollowsTheCurrentSessionAndDetachesTheReplacedModel() throws {
        let first = try Fixture(), second = try Fixture()
        defer { first.cleanup(); second.cleanup() }
        let scene = TogetherSceneSession(model: first.model)
        var invalidations = 0
        let token = scene.objectWillChange.sink { invalidations += 1 }
        defer { token.cancel() }
        first.model.show(.giftHistory)
        #expect(invalidations > 0)
        scene.model = second.model
        let afterReplacement = invalidations
        first.model.dismissSheet()
        #expect(invalidations == afterReplacement)
        second.model.show(.giftHistory)
        #expect(invalidations > afterReplacement)
    }
    @Test func offlineReactUpdatesTheSameTaskRepository() async throws {
        _ = NSApplication.shared
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        let previous = model.engine.workspace
        let id = try model.engine.createTask(title: "Synthetic <work> & \"test\"")
        #expect(previous.pending.isEmpty)
        #expect(model.engine.workspace !== previous)
        model.openPlans(.tasks)
        let host = NSHostingView(rootView: WorkspaceHost(model: model))
        let screen = Offscreen(host)
        defer { screen.close() }
        try #require(try await screen.wait("document.querySelector('.subject')?.innerText.includes('<work>') === true"))
        let message = "window.webkit.messageHandlers.togetherSetup.postMessage(JSON.stringify({action:'toggle',token:'Plans',value:'\(id.uuidString)',filter:'pending'}))"
        try #require(try await screen.wait("document.querySelector('.toggle').click(); " + message + "; true"))
        try #require(try await screen.wait("!!document.querySelector('.empty')"))
        #expect(model.completedTasks.map(\.id) == [id])
        #expect(model.pendingTasks.isEmpty)
        try #require(try await screen.wait("document.querySelectorAll('[role=radio]')[1].click(); true"))
        try #require(try await screen.wait("!!document.querySelector('.subject s')"))
        #expect(model.taskFilter == .completed)
        #expect(try model.engine.repository.allOperations().filter { $0.operation.entityId == id }.count == 2)
        try model.engine.deleteTask(id)
        try #require(try await screen.wait("!!document.querySelector('.empty')"))
        #expect(model.completedTasks.isEmpty)
        let first = try #require(screen.locate(host))
        for section in [AppSection.wishes, .finances, .settings, .connection, .home, .plans] {
            let target = "nav." + section.rawValue.lowercased()
            try #require(try await screen.wait("document.getElementById('\(target)').click(); true"))
            try #require(try await screen.wait("document.getElementById('\(target)')?.getAttribute('aria-current') === 'page'"))
            #expect(model.section == section)
            #expect(screen.locate(host) === first)
        }
    }

    @Test func removingAnOpenedGiftKeepsTheNextEnvelopeSealed() async throws {
        _ = NSApplication.shared
        let fixture = try Fixture(), partner = try Fixture()
        defer { fixture.cleanup(); partner.cleanup() }
        let model = fixture.model, a = model.engine, b = partner.model.engine
        try a.authorize(PairedPeer(descriptor: b.identity.descriptor, host: "127.0.0.1", port: 58432))
        try b.authorize(PairedPeer(descriptor: a.identity.descriptor, host: "127.0.0.1", port: 58431))
        try a.merge(b.operations)
        try b.merge(a.operations)
        var draft = LoveGiftDraft()
        draft.text = "local sample"
        let first = try a.sendGift(draft)
        draft.text = "private sentinel"
        let second = try b.sendGift(draft)
        try a.merge(b.operations)
        let ids = [first, second]
        model.show(.giftReveal(ids, false))
        let screen = Offscreen(NSHostingView(rootView: GiftRevealView(model: model, giftIds: ids)))
        defer { screen.close() }
        let slider = "document.getElementById('gift.open')?.querySelector('[role=slider]')"
        // This offscreen test exercises the native boundary. WebKit suspends
        // the slider's animation clock in a hidden view. The gesture itself
        // is covered by browser and visible-window UI tests.
        let complete = """
        window.webkit.messageHandlers.togetherSetup.postMessage(JSON.stringify({
            action:'open', value:JSON.parse(window.togetherSetup.screen).id
        })); true
        """
        try #require(try await screen.wait("!!" + slider))
        try #require(try await screen.wait(complete))
        for _ in 0..<80 where a.presentation(first).openedAt == nil { try await Task.sleep(nanoseconds: 30_000_000) }
        try #require(a.presentation(first).openedAt != nil)
        // An outgoing SwiftUI transition can still contain the previous slider.
        for _ in 0..<80 where screen.locate(screen.host) != nil { try await Task.sleep(nanoseconds: 30_000_000) }
        try #require(screen.locate(screen.host) == nil)
        try a.deleteGift(first)
        try #require(try await screen.wait("!!" + slider + " && JSON.parse(window.togetherSetup.screen).id === '\(second.uuidString)' && !document.body.innerText.includes('private sentinel') && !window.togetherSetup.screen.includes('private sentinel')"))
        #expect(a.presentation(second).openedAt == nil)
        try #require(try await screen.wait(complete))
        for _ in 0..<80 where a.presentation(second).openedAt == nil { try await Task.sleep(nanoseconds: 30_000_000) }
        #expect(a.presentation(second).openedAt != nil)
    }

    @MainActor private final class Offscreen {
        let host: NSView
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 468), styleMask: [.borderless], backing: .buffered, defer: false)
        init(_ host: NSView) {
            self.host = host
            window.contentView = host
            window.alphaValue = 0
            host.layoutSubtreeIfNeeded()
        }
        func close() { window.orderOut(nil); window.contentView = nil }
        func locate(_ view: NSView) -> WKWebView? {
            if let web = view as? WKWebView { return web }
            for child in view.subviews { if let web = locate(child) { return web } }
            return nil
        }
        func wait(_ test: String) async throws -> Bool {
            for _ in 0..<150 {
                if let web = locate(host) {
                    let success: Bool = try await withCheckedThrowingContinuation { continuation in
                        web.evaluateJavaScript(test) { result, error in
                            if let error { continuation.resume(throwing: error) }
                            else { continuation.resume(returning: result as? Bool == true) }
                        }
                    }
                    if success { return true }
                }
                try await Task.sleep(nanoseconds: 40_000_000)
            }
            return false
        }
    }

    @Test func financeEditorOfflineWebKitSavesOneDeposit() async throws {
        _ = NSApplication.shared
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        model.showFinance(.deposit(nil, false))
        let session = FinanceEditorSession(model, .deposit(nil, false))
        let host = TogetherWebView(page: session.page, perform: session.handle)
        let web = host.makeView(host.makeCoordinator())
        web.frame = NSRect(x: 0, y: 0, width: 320, height: 568)
        defer { web.configuration.userContentController.removeScriptMessageHandler(forName: "togetherSetup") }
        func run(_ js: String) async throws -> Bool {
            try await withCheckedThrowingContinuation { continuation in
                web.evaluateJavaScript(js) { value, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: value as? Bool == true) }
                }
            }
        }
        for _ in 0..<100 {
            if try await run("!!document.getElementById('finance.amount.original')") { break }
            try await Task.sleep(nanoseconds: 40_000_000)
        }
        try #require(try await run("""
            const field = document.getElementById('finance.amount.original')
            Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(field,'123.45')
            field.dispatchEvent(new Event('input',{bubbles:true}))
            true
            """))
        try #require(try await run("""
            const save = document.getElementById('finance.save')
            save.click()
            save.click()
            !save.disabled
            """))
        for _ in 0..<50 where model.sheet != nil { try await Task.sleep(nanoseconds: 40_000_000) }
        #expect(session.page.error.isEmpty)
        #expect(model.sheet == nil)
        #expect(model.engine.snapshot.finance.reserves.values.map { $0.amount.finalCNYMinor } == [12345])
    }

    @Test func financeEditorPreviewsWithoutWritingAndRejectsDuplicateSaves() throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let model = fixture.model, engine = model.engine
        let sheet = FinanceSheet.expense(nil)
        model.showFinance(sheet)
        let editor = FinanceEditorSession(model, sheet)
        let count = engine.operations.count
        var form = editor.page.values
        form["action"] = "preview"
        form["token"] = editor.page.token
        form["revision"] = "first"
        form["title"] = "合计  Dinner"
        form["notes"] = "A1  ·  晚餐"
        form["currency"] = "JPY"
        form["original"] = "600"
        form["actualCNY"] = "29.30"
        form["date"] = "2026-12-26"
        editor.handle(form)
        #expect(editor.page.preview == [FinanceMoney.display(2930)])
        #expect(engine.operations.count == count)
        form["action"] = "save"
        form["date"] = "2026-02-29"
        editor.handle(form)
        #expect(!editor.page.error.isEmpty && engine.operations.count == count && model.sheet != nil)
        form["date"] = "2026-12-26"
        editor.handle(form)
        editor.handle(form)
        #expect(engine.operations.count == count + 1)
        #expect(model.sheet == nil)
        let entry = try #require(engine.snapshot.finance.expenses.values.first)
        #expect(entry.occurredOn.iso == "2026-12-26")
        #expect(entry.notes == form["notes"] && entry.amount.finalCNYMinor == 2930)
        #expect(entry.amount.originalMinor == 600 && entry.amount.currencyCode == "JPY")
        model.showFinance(.expense(entry.id))
        let edit = FinanceEditorSession(model, .expense(entry.id))
        edit.handle(form)
        #expect(model.sheet != nil)
        edit.handle(["action":"cancel", "token":edit.page.token])
        #expect(model.sheet == nil && engine.operations.count == count + 1)
    }

    @Test func financeEditorPreservesSettingsThroughPrivateCardAndCancel() throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let model = fixture.model, engine = model.engine
        model.showFinance(.settings)
        let editor = FinanceEditorSession(model, .settings)
        let count = engine.operations.count
        var form = editor.page.values
        form["scope"] = "personal"
        form["personalZone"] = "Asia/Tokyo"
        form["action"] = "card"
        form["token"] = editor.page.token
        editor.handle(form)
        #expect(editor.page.type == "card")
        var card = editor.page.values
        card["action"] = "save"
        card["token"] = editor.page.token
        card["name"] = "Fixture"
        card["bank"] = "Fixture bank"
        card["lastFour"] = "007"
        editor.handle(card)
        #expect(!editor.page.error.isEmpty && engine.visiblePaymentMethods.isEmpty)
        card["lastFour"] = "0007"
        editor.handle(card)
        editor.handle(card)
        #expect(engine.visiblePaymentMethods.map(\.lastFour) == ["0007"])
        #expect(editor.page.type == "settings" && editor.page.values["personalZone"] == "Asia/Tokyo")
        #expect(engine.operations.count == count && engine.snapshot.finance.paymentMethods.isEmpty)
        form["action"] = "save"
        form["sharedDay"] = "19"
        form["personalZone"] = "bad-zone"
        editor.handle(form)
        #expect(engine.operations.count == count)
        editor.handle(["action":"cancel", "token":editor.page.token])
        #expect(model.sheet == nil && engine.operations.count == count)
    }

    @Test func financeEditorBillCalendarAndFrozenRate() throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let model = fixture.model, engine = model.engine
        model.showFinance(.bill(nil))
        let editor = FinanceEditorSession(model, .bill(nil))
        var form = editor.page.values
        form["token"] = editor.page.token
        form["action"] = "save"
        form["title"] = "Test subscription"
        form["currency"] = "USD"
        form["original"] = "12.50"
        form["rate"] = "7.1"
        form["quoted"] = "2026-12-21"
        form["day"] = "31"
        form["customStart"] = "true"
        form["start"] = "2030-02-28"
        form["specificTime"] = "true"
        form["time"] = "24:00"
        editor.handle(form)
        #expect(engine.snapshot.finance.bills.isEmpty)
        form["time"] = "13:25"
        editor.handle(form)
        let bill = try #require(engine.snapshot.finance.bills.values.first)
        #expect(bill.startMonth.iso == "2030-02" && bill.minuteOfDay == 805)
        #expect(bill.defaultAmount.exchangeRate?.quotedOn.iso == "2026-12-21")
        #expect(bill.defaultAmount.finalCNYMinor == 8875)
        let occurrence = try engine.snapshot.finance.occurrence(bill, month: bill.startMonth)
        #expect(occurrence.date.iso == "2030-02-28")
    }

    @MainActor private final class Fixture {
        let root: URL
        let suite: String
        let defaults: UserDefaults
        let model: ApplicationModel
        init() throws {
            var project = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            for _ in 0..<5 { project.deleteLastPathComponent() }
            root = project.appendingPathComponent("qa/results/compatibility-20261024/observation-tests/" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            suite = "com.together.ui-observation." + UUID().uuidString
            guard let defaults = UserDefaults(suiteName: suite) else { throw CocoaError(.fileWriteUnknown) }
            self.defaults = defaults
            let repository = try TogetherRepository(url: root.appendingPathComponent("Together.store"), backend: .legacySQLite)
            let engine = try ReplicaEngine(repository: repository, identity: DeviceIdentity(), mediaRoot: root.appendingPathComponent("Media"))
            model = ApplicationModel(engine: engine, defaults: defaults, useBundledService: false)
        }
        func cleanup() {
            model.suspendNetworking()
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
    }
}
