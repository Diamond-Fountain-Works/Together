import XCTest
import AppKit
import CryptoKit
import ApplicationServices
import TogetherCore

@MainActor final class TogetherUITests: XCTestCase {
    private var app: XCUIApplication!
    private var root: URL!
    // macOS WKWebView exposes the accessible name and role, not the DOM id.
    private func localized(_ key: String) -> NSPredicate {
        let names = AppLanguage.allCases.map { Copy.text(key, language: $0) }
        return NSPredicate(format: "label IN %@ OR title IN %@", names, names)
    }
    private func link(_ key: String) -> XCUIElement {
        app.links.matching(localized(key)).firstMatch
    }
    private func button(_ key: String) -> XCUIElement {
        app.buttons.matching(localized(key)).firstMatch
    }
    private func input(_ key: String) -> XCUIElement {
        app.textFields.matching(localized(key)).firstMatch
    }
    private func containingButton(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR title CONTAINS %@", title, title)).firstMatch
    }
    private var grantRecord: XCUIElement {
        containingButton(Copy.format("plans.grant.quantity", language: .chinese, "3"))
    }
    private func currencyOption(_ code: String) -> XCUIElement {
        // The currency list uses aria-pressed. WebKit maps it to a checkbox.
        app.checkBoxes.matching(NSPredicate(format: "title CONTAINS %@ OR label CONTAINS %@", code, code)).firstMatch
    }
    private var giftSlider: XCUIElement {
        app.sliders.matching(localized("setup.slide.open")).firstMatch
    }
    private func openGift() {
        let slider = giftSlider
        XCTAssertTrue(slider.waitForExistence(timeout: 8))
        let start = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.09, dy: 0.5))
        let end = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5))
        start.click(forDuration: 0.2, thenDragTo: end)
        XCTAssertTrue(slider.waitForNonExistence(timeout: 10))
    }
    private var currencySearch: XCUIElement {
        app.descendants(matching: .any).matching(localized("finance.currency.search")).firstMatch
    }
    private var currencyTrigger: XCUIElement {
        let name = Copy.text("finance.amount.currency", language: .chinese)
        return app.popUpButtons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }
    override func tearDown() {
        app?.terminate()
        if let root { try? FileManager.default.removeItem(at: root) }
        super.tearDown()
    }
    private func launch(page: String = "home", populated: Bool = false, dark: Bool = false, reduce: Bool = false, compact: Bool = false, name: String = "behavior", language: String? = "zh-Hans") {
        app?.terminate()
        if let root { try? FileManager.default.removeItem(at: root) }
        // The runner's container tmp belongs to another app's protected data.
        // Use an explicit owner-only shared tmp root, never Documents or a
        // production Application Support/container path.
        root = URL(fileURLWithPath: "/private/tmp/together-ui-qa", isDirectory: true).appendingPathComponent("together-ui-" + UUID().uuidString)
        do { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) }
        catch { XCTFail("Cannot create isolated QA root: \(error)"); return }
        guard let verifiedPath = ProcessInfo.processInfo.environment["TOGETHER_UI_VERIFIED_APP_PATH"],
              Bundle(path: verifiedPath)?.bundleIdentifier == "com.together.app.qa" else {
            XCTFail("Launch refused: verified QA host path is missing or invalid"); return
        }
        // The default instance uses the verified xctestrun target URL. A bundle
        // ID lookup can select an older QA build registered in Launch Services.
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-NSDoubleLocalizedStrings", "NO", "-ApplePersistenceIgnoreState", "YES"]
        app.launchEnvironment = ["TOGETHER_UI_ROOT":root.path, "TOGETHER_UI_PAGE":page, "TOGETHER_UI_STATE":populated ? "populated" : "empty", "TOGETHER_UI_MODE":dark ? "dark" : "light", "TOGETHER_UI_REDUCE_MOTION":reduce ? "1" : "0", "TOGETHER_UI_COMPACT":compact ? "1" : "0", "TOGETHER_UI_CASE":name]
        if let language { app.launchEnvironment["TOGETHER_UI_LANGUAGE"] = language }
        if let relay = ProcessInfo.processInfo.environment["TOGETHER_UI_RELAY_URL"] { app.launchEnvironment["TOGETHER_UI_RELAY_URL"] = relay }
        if ProcessInfo.processInfo.environment["TOGETHER_QA_LEGACY_STORAGE"] == "1" { app.launchEnvironment["TOGETHER_QA_LEGACY_STORAGE"] = "1" }
        continueAfterFailure = false
        print("QA_RUNNER_AX_TRUSTED \(AXIsProcessTrusted())")
        app.launch()
        reopenQAHost()
        app.activate()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        if page.hasPrefix("devices") || ["changes","gifts","finance-settings","reveal"].contains(page) {
            XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 20))
        } else {
            XCTAssertTrue(link("nav.home").waitForExistence(timeout: 15))
        }
        if compact { XCTAssertEqual(app.windows.firstMatch.frame.width, 900, accuracy: 2, "Compact fixture must actually resize the window") }
    }
    func testSettingsGlobeLanguageSwitchAndPersistence() throws {
        launch(page: "tasks", populated: true, name: "language-switch", language: "zh-Hans")
        XCTAssertFalse(app.descendants(matching: .any)["sidebar.language"].firstMatch.exists)
        link("nav.settings").click()
        let language = app.popUpButtons.matching(localized("language.title")).firstMatch
        XCTAssertTrue(language.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(language.frame.width, 50, "The closed language control is an icon, not a visible picker")
        language.click()
        app.menuItems["英语"].click()
        XCTAssertTrue(app.links["Home"].waitForExistence(timeout: 5))
        try screenshot("language-en-settings")
        link("nav.plans").click()
        button("copy.action.718e58cc20d6").click()
        XCTAssertTrue(input("copy.guidance.c3405f8c7d9d").waitForExistence(timeout: 5))
        try screenshot("language-en-task-editor")
        button("copy.action.2cd0f3be8738").click()
        try screenshot("language-en-plans")
        launch(page: "settings", populated: true, name: "language-restart", language: nil)
        XCTAssertTrue(app.links["Home"].waitForExistence(timeout: 5))
        app.popUpButtons.matching(localized("language.title")).firstMatch.click()
        app.menuItems["Chinese"].click()
        XCTAssertTrue(app.links["首页"].waitForExistence(timeout: 5))
        try screenshot("language-zh-settings")
    }

    func testBilingualCandidateScreens() throws {
        for language in ["zh-Hans", "en"] {
            for dark in [false, true] {
                for page in ["home", "tasks", "wishes", "reserves", "expenses", "bills", "settings", "reveal"] {
                    let name = "language-" + language + "-" + page + (dark ? "-dark" : "-light")
                    launch(page: page, populated: true, dark: dark, reduce: true, name: name, language: language)
                    if page == "reveal" {
                        XCTAssertTrue(giftSlider.waitForExistence(timeout: 8))
                        XCTAssertFalse(app.staticTexts["gift.privateText"].exists)
                    }
                    try screenshot(name)
                    if page == "reveal" {
                        openGift()
                        XCTAssertTrue(app.buttons["gift.received"].waitForExistence(timeout: 5))
                        let dateElement = app.staticTexts["gift.sentDate"]
                        XCTAssertTrue(dateElement.waitForExistence(timeout: 5))
                        let date = dateElement.label + (dateElement.value as? String ?? "")
                        print("GIFT_DATE_AX", language, dateElement.debugDescription)
                        XCTAssertTrue(date.contains("2026"), "Gift date must expose its real formatted timestamp: " + date)
                        if language == "en" { XCTAssertFalse(date.contains("年") || date.contains("月") || date.contains("日"), "English gift dates must use English formatting") }
                        else { XCTAssertTrue(date.contains("月") || date.contains("/"), "Chinese gift date: " + date) }
                        try screenshot(name + "-opened")
                    }
                }
            }
        }
    }

    private func reopenQAHost() {
        guard let verifiedPath = ProcessInfo.processInfo.environment["TOGETHER_UI_VERIFIED_APP_PATH"],
              Bundle(path: verifiedPath)?.bundleIdentifier == "com.together.app.qa" else {
            return XCTFail("Reopen refused: verified QA host is missing")
        }
        // XCTest launches without the normal macOS reopen event. Await that
        // event here, before any assertion/termination; the host must never
        // schedule a later bundle relaunch from its own delegate.
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.bundleURL?.standardizedFileURL.path == URL(fileURLWithPath: verifiedPath).standardizedFileURL.path
        }
        XCTAssertEqual(running.count, 1, "Exactly one verified QA host must be running")
        guard let process = running.first, running.count == 1 else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = false
        configuration.activates = true
        configuration.arguments = app.launchArguments
        configuration.environment = app.launchEnvironment
        let reopened = expectation(description: "Reopen the existing isolated QA process")
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: verifiedPath), configuration: configuration) { result, error in
            XCTAssertNil(error)
            XCTAssertEqual(result?.processIdentifier, process.processIdentifier, "Reopen must not create another QA process")
            reopened.fulfill()
        }
        wait(for: [reopened], timeout: 10)
    }
    private func screenshot(_ name: String) throws {
        // Presence of the final button precedes the end of the spring and
        // delayed content transitions. Snapshot the settled state while the
        // behavior tests continue to exercise the actual animation.
        if name.hasSuffix("-normal-opened") {
            // Opening changes layout underneath the pointer; keep photo-hover
            // controls out of this resting-state fixture, without hiding them
            // in the product or changing system pointer preferences.
            app.sheets.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).hover()
            Thread.sleep(forTimeInterval: 1)
        }
        let window = app.windows.firstMatch
        XCTAssertTrue(window.exists)
        XCTAssertLessThanOrEqual(app.sheets.count, 1, "Only one modal sheet may be presented")
        // Native sheets/popovers may extend beyond a compact parent window.
        // Screenshot the actual owned element, not a clipped parent-window crop.
        let target = app.popovers.firstMatch.exists ? app.popovers.firstMatch : app.sheets.firstMatch.exists ? app.sheets.firstMatch : window
        let scope = target.elementType == .popover ? "popover" : target.elementType == .sheet ? "sheet" : "window"
        let targetFrame = target.frame, windowFrame = window.frame
        let shot = target.screenshot()
        let attachment = XCTAttachment(screenshot: shot); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
        let metadata = XCTAttachment(string: "Native XCTest scope: \(scope); frame: \(targetFrame); fixture window: \(windowFrame)")
        metadata.name = name + "-capture-scope"; metadata.lifetime = .keepAlways; add(metadata)
    }
    private func enterCommittedSearch(_ text: String) {
        // Test locale does not select the Mac's keyboard input source. Pinyin
        // can keep typeText's Latin fixture in marked composition. A native
        // Cmd+V commits the exact deterministic query without changing the
        // user's input method, and the complete clipboard is restored.
        let pasteboard = NSPasteboard.general
        let saved = (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types { if let bytes = item.data(forType: type) { copy.setData(bytes, forType: type) } }
            return copy
        }
        pasteboard.clearContents(); pasteboard.setString(text, forType: .string)
        let testChange = pasteboard.changeCount
        defer {
            if pasteboard.changeCount == testChange {
                pasteboard.clearContents()
                if !saved.isEmpty { pasteboard.writeObjects(saved) }
            }
        }
        let field = currencySearch
        field.click(); field.typeKey("v", modifierFlags: .command)
        // The Pinyin input indicator is a short-lived AX dialog near the field.
        // Waiting on the application's live query avoids retaining its identity
        // while XCTest's automatic interruption handler attempts the next click.
        // A genuine persistent dialog fails this wait; no permission is granted.
        let inputUIClosed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 0"), object: app.dialogs)
        XCTAssertEqual(XCTWaiter.wait(for: [inputUIClosed], timeout: 8), .completed, "Native input UI must settle before resolving a currency row")
    }
    func testCurrencySearchWithCurrentInputMethod() throws {
        for dark in [false, true] {
            launch(page: "bills", dark: dark, reduce: true, compact: true)
            button("finance.action.new.bills").click()
            currencyTrigger.click()
            XCTAssertTrue(currencySearch.waitForExistence(timeout: 5))
            enterCommittedSearch(dark ? "日元" : "JPY")
            let filtered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: currencyOption("CNY"))
            XCTAssertEqual(XCTWaiter.wait(for: [filtered], timeout: 5), .completed)
            let yen = currencyOption("JPY")
            XCTAssertTrue(yen.waitForExistence(timeout: 5))
            XCTAssertTrue(yen.isHittable)
            yen.click()
            XCTAssertFalse(currencySearch.exists)
            XCTAssertTrue(currencyTrigger.label.contains("JPY") || currencyTrigger.title.contains("JPY"))
            button("copy.action.2cd0f3be8738").click()
            XCTAssertEqual(app.sheets.count, 0)
        }
    }
    func testSharedChangeReviewPrivacyAndClosableHistory() throws {
        for dark in [false,true] {
            launch(page:"changes",populated:true,dark:dark,reduce:true,compact:true)
            let close=app.buttons["changes.close"]
            XCTAssertTrue(close.waitForExistence(timeout:8));XCTAssertTrue(close.isHittable)
            XCTAssertTrue(app.descendants(matching: .any)["changes.list"].firstMatch.waitForExistence(timeout:8))
            XCTAssertFalse(app.staticTexts["PRIVATE_FIXTURE_GIFT_CONTENT"].exists)
            // macOS groups the disposition with the rest of its row. Scope
            // the query to actual change rows, and assert a real state change.
            let reviewed = app.descendants(matching: .any)["changes.list"].firstMatch.descendants(matching: .any)
                .matching(NSPredicate(format:"label CONTAINS %@ OR value CONTAINS %@","已查看","已查看")).firstMatch
            XCTAssertFalse(reviewed.exists)
            let review=app.buttons["changes.review"];XCTAssertTrue(review.isEnabled);review.click()
            XCTAssertTrue(reviewed.waitForExistence(timeout:5))
            close.click();XCTAssertEqual(app.sheets.count,0)
            XCTAssertFalse(giftSlider.exists)
        }
    }
    func testSharedChangeReviewCandidateScreenshots() throws {
        for dark in [false,true] {for populated in [false,true] {
            let name="changes-"+(populated ? "populated":"empty")+"-"+(dark ? "dark":"light")+"-compact-reduced"
            launch(page:"changes",populated:populated,dark:dark,reduce:true,compact:true,name:name)
            XCTAssertTrue(app.buttons["changes.close"].waitForExistence(timeout:8))
            if populated {XCTAssertTrue(app.descendants(matching: .any)["changes.list"].firstMatch.waitForExistence(timeout:8))}
            try screenshot(name)
        }}
    }
    func testNavigationAndNoPersistentGiftUI() {
        launch()
        XCTAssertFalse(app.staticTexts["Daily Love Gift"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["nav.gifts"].exists)
        for id in ["nav.tasks", "nav.upcoming", "nav.completed", "nav.story"] {
            XCTAssertFalse(app.descendants(matching: .any)[id].exists)
        }
        let plans = link("nav.plans")
        let wishes = link("nav.wishes")
        XCTAssertLessThan(plans.frame.minY, wishes.frame.minY)
        XCTAssertEqual(plans.frame.minX, wishes.frame.minX, accuracy: 2)
        for id in ["nav.plans", "nav.wishes", "nav.connection", "nav.settings", "nav.home"] {
            let item = link(id); XCTAssertTrue(item.isHittable); item.click()
        }
        XCTAssertFalse(app.radioGroups["plans.mode"].exists)
    }
    private func saveDeviceFile(_ filename: String) {
        let save = app.dialogs["save-panel"].buttons["OKButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 8)); save.click()
        // A click has returned before runModal's caller has necessarily written
        // the export. Wait for the observable file, not a guessed delay.
        let file = root.appendingPathComponent("user-export").appendingPathComponent(filename)
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            FileManager.default.fileExists(atPath: file.path)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 10), .completed)
    }
    private func openDeviceFile(_ filename: String) {
        let panel = app.dialogs["open-panel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 8))
        // A column browser's ScrollView aggregates its children's labels. Do
        // not match that container as though it were the selectable filename.
        // The fixture supplies the actual native panel's starting directory.
        // Select its filename in a native list. Column-view ancestors can push
        // an otherwise existing filename offscreen. Restore the panel's view
        // before opening; no keyboard path entry or input-source change is used.
        let previousView = panel.browsers["ColumnView"].exists ? "3" : panel.outlines["ListView"].exists ? "2" : "1"
        if previousView != "2" { panel.typeKey("2", modifierFlags: .command) }
        XCTAssertTrue(panel.outlines["ListView"].waitForExistence(timeout: 8))
        let stem = (filename as NSString).deletingPathExtension
        let file = panel.outlines["ListView"].textFields.matching(NSPredicate(format: "value == %@ OR value == %@ OR label == %@ OR label == %@", filename, stem, filename, stem)).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 8))
        XCTAssertTrue(file.isHittable)
        file.click()
        if previousView != "2" { panel.typeKey(previousView, modifierFlags: .command) }
        let button = panel.buttons["OKButton"]; XCTAssertTrue(button.isEnabled); button.click()
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: panel)
        XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 8), .completed)
    }
    private func deviceButton(_ id: String) -> XCUIElement {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 15))
        for _ in 0..<6 where !button.isHittable { app.sheets.firstMatch.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -260) }
        for _ in 0..<12 where !button.isHittable { app.sheets.firstMatch.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: 260) }
        XCTAssertTrue(button.isHittable)
        return button
    }
    private func checkDeviceToggle(_ id: String) {
        let toggle = app.descendants(matching: .any)[id].descendants(matching: .checkBox).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        for _ in 0..<6 where !toggle.isHittable { app.sheets.firstMatch.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -220) }
        toggle.click()
    }
    func testDeviceControllerAuthorizesAndRevokes() async throws {
        launch(page: "devices", name: "device-controller")
        let add = deviceButton("devices.add")
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: add)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 25), .completed)
        add.click(); saveDeviceFile(Copy.text("device.file.offer", language: .chinese))
        let output = root.appendingPathComponent("user-export")
        let offer = try CanonicalJSON.decode(DeviceEnrollmentOffer.self, from: Data(contentsOf: output.appendingPathComponent(Copy.text("device.file.offer", language: .chinese))))
        let workspace = DeviceEnrollmentWorkspace(root: root.appendingPathComponent("independent-device"))
        let request = try workspace.stage(offer: offer, name: "UI_INDEPENDENT_DEVICE", verified: true, now: .now)
        try CanonicalJSON.encode(request).write(to: output.appendingPathComponent(Copy.text("device.file.request", language: .chinese)))
        deviceButton("devices.importRequest").click(); openDeviceFile(Copy.text("device.file.request", language: .chinese))
        XCTAssertTrue(app.buttons["devices.authorize"].waitForExistence(timeout: 8)); XCTAssertFalse(app.buttons["devices.authorize"].isEnabled)
        checkDeviceToggle("devices.verifyRequest")
        deviceButton("devices.authorize").click(); saveDeviceFile(Copy.text("device.file.completion", language: .chinese))
        let completion = try CanonicalJSON.decode(DeviceEnrollmentCompletion.self, from: Data(contentsOf: output.appendingPathComponent(Copy.text("device.file.completion", language: .chinese))))
        let device = try workspace.complete(completion, offerId: offer.body.id, verified: true)
        let statusId = "devices.state." + device.identity.descriptor.deviceId.uuidString
        let offline = app.staticTexts[statusId]
        let showsOffline = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@ OR value == %@", "离线", "离线"), object: offline)
        XCTAssertEqual(XCTWaiter.wait(for: [showsOffline], timeout: 8), .completed)
        try screenshot("devices-authorized-offline-light-candidate")
        let trust = try SpaceAuthorization.restore(completion.body.archive)
        let store = try AuthorizedReplicationStore(repository: device.repository, identity: device.identity, authorization: trust)
        try await store.restore()
        let service = try C1ReplicationService(engine: device, binding: completion.body.binding, store: store)
        defer { service.stop() }
        await service.start()
        let deadline = CompatibilityClock.now.advanced(by: .seconds(30))
        while service.state != .connected || service.completedSyncCount == 0 || device.operations.isEmpty {
            guard CompatibilityClock.now < deadline else { return XCTFail("Independent device failed to sync: \(service.errorMessage ?? "none")") }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertFalse(device.operations.isEmpty)
        try screenshot("devices-controller-light-candidate")
        deviceButton("devices.revoke." + device.identity.descriptor.deviceId.uuidString).click()
        deviceButton("devices.revoke.confirm").click()
        let stopped = CompatibilityClock.now.advanced(by: .seconds(20))
        while service.state != .error {
            guard CompatibilityClock.now < stopped else { return XCTFail("Revoked device still appeared connected") }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let revoked = app.descendants(matching: .any)["devices.state." + device.identity.descriptor.deviceId.uuidString]
        XCTAssertTrue(revoked.waitForExistence(timeout: 8))
        XCTAssertTrue(revoked.label.contains("已撤销") || (revoked.value as? String)?.contains("已撤销") == true)
        try screenshot("devices-revoked-light-candidate")
        deviceButton("devices.close").click()
    }
    func testNewDeviceJoinsThroughNativeFilesAndSyncsHistory() throws {
        launch(page: "devices-join", dark: true, reduce: true, name: "device-join")
        deviceButton("devices.importOffer").click(); openDeviceFile(Copy.text("device.file.offer", language: .chinese))
        XCTAssertTrue(app.buttons["devices.exportRequest"].waitForExistence(timeout: 8)); XCTAssertFalse(app.buttons["devices.exportRequest"].isEnabled)
        checkDeviceToggle("devices.verifyOffer")
        deviceButton("devices.exportRequest").click(); saveDeviceFile(Copy.text("device.file.request", language: .chinese))
        let completion = root.appendingPathComponent("user-export").appendingPathComponent(Copy.text("device.file.completion", language: .chinese))
        let received = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in FileManager.default.fileExists(atPath: completion.path) }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [received], timeout: 25), .completed)
        deviceButton("devices.importCompletion").click(); openDeviceFile(Copy.text("device.file.completion", language: .chinese))
        XCTAssertTrue(app.buttons["devices.use"].waitForExistence(timeout: 8)); XCTAssertFalse(app.buttons["devices.use"].isEnabled)
        checkDeviceToggle("devices.verifyCompletion")
        deviceButton("devices.use").click()
        XCTAssertTrue(app.descendants(matching: .any)["nav.connection"].waitForExistence(timeout: 15))
        app.descendants(matching: .any)["nav.connection"].click()
        deviceButton("connection.devices").click()
        let history = app.staticTexts["devices.historyState"]
        // Native macOS StaticText exposes its string as AXValue on this SDK.
        let synced = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@ OR value == %@", "本次历史同步已完成", "本次历史同步已完成"), object: history)
        XCTAssertEqual(XCTWaiter.wait(for: [synced], timeout: 30), .completed)
        try screenshot("devices-joined-dark-reduced-candidate")
        deviceButton("devices.close").click()
    }
    func testLegacyMigrationRequiresTwoSignedConfirmations() throws {
        launch(page: "devices-migration", name: "device-migration")
        deviceButton("devices.migration.begin").click(); saveDeviceFile(Copy.text("device.file.migration", language: .chinese))
        let file = root.appendingPathComponent("user-export/Together-Migration-Cosigned.json")
        let signed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in FileManager.default.fileExists(atPath: file.path) }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [signed], timeout: 25), .completed)
        deviceButton("devices.migration.import").click(); openDeviceFile("Together-Migration-Cosigned.json")
        XCTAssertTrue(app.buttons["devices.migration.activate"].waitForExistence(timeout: 8)); XCTAssertFalse(app.buttons["devices.migration.activate"].isEnabled)
        checkDeviceToggle("devices.migration.verify")
        deviceButton("devices.migration.activate").click()
        XCTAssertTrue(app.buttons["devices.add"].waitForExistence(timeout: 25))
        try screenshot("devices-migration-confirmed-light-candidate")
        deviceButton("devices.close").click()
    }
    private func filter(_ title: String) {
        let control = app.radioGroups[Copy.text("plans.filter.label", language: .chinese)]
        XCTAssertTrue(control.waitForExistence(timeout: 5))
        control.radioButtons.matching(localized(title == "Completed" ? "nav.completed" : "plans.filter.pending")).firstMatch.click()
    }
    private func taskButton(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "title BEGINSWITH %@ OR label BEGINSWITH %@", title, title)).firstMatch
    }
    private func mode(_ name: String) {
        let item = link(name == "wishes" ? "nav.wishes" : "nav.plans")
        XCTAssertTrue(item.isHittable)
        item.click()
        if name == "wishes" {
            XCTAssertTrue(button("plans.action.addWishes").waitForExistence(timeout: 5))
        } else {
            XCTAssertTrue(app.radioGroups[Copy.text("plans.filter.label", language: .chinese)].waitForExistence(timeout: 5))
        }
    }
    func testPlansFiltersSharedEditorAndHomeRouting() throws {
        launch(populated: true)
        containingButton(Copy.text("plans.filter.pending", language: .chinese)).click()
        XCTAssertTrue(button("copy.action.718e58cc20d6").waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(localized("copy.action.718e58cc20d6")).count, 1)
        XCTAssertTrue(taskButton("OVERDUE_FIXTURE").exists)
        XCTAssertTrue(taskButton("UNDATED_FIXTURE").exists)
        XCTAssertFalse(taskButton("整理书架").exists)
        XCTAssertEqual(app.radioGroups[Copy.text("plans.filter.label", language: .chinese)].radioButtons.count, 2)
        XCTAssertFalse(app.radioGroups[Copy.text("plans.filter.label", language: .chinese)].radioButtons["Upcoming"].exists)
        XCTAssertTrue(taskButton("一起买菜").exists)
        XCTAssertTrue(taskButton("FUTURE_FIXTURE").exists)
        XCTAssertTrue(taskButton("OVERDUE_FIXTURE").exists)
        XCTAssertTrue(taskButton("UNDATED_FIXTURE").exists)
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(input("copy.guidance.c3405f8c7d9d").waitForExistence(timeout: 5))
        button("copy.action.2cd0f3be8738").click()
        filter("Completed")
        XCTAssertFalse(button("copy.action.718e58cc20d6").exists)
        try screenshot("plans-completed-light")
        let completed = taskButton("整理书架")
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: completed)
        XCTAssertEqual(XCTWaiter.wait(for: [hittable], timeout: 5), .completed)
        completed.click()
        XCTAssertTrue(input("copy.guidance.c3405f8c7d9d").waitForExistence(timeout: 5))
        XCTAssertEqual(input("copy.guidance.c3405f8c7d9d").value as? String, "整理书架")
        app.checkBoxes.matching(localized("nav.completed")).firstMatch.click()
        button("copy.action.a3030bf8f16d").click()
        XCTAssertTrue(app.descendants(matching: .any)["plans.tasks.empty"].waitForExistence(timeout: 5))
        filter("Pending")
        XCTAssertTrue(taskButton("整理书架").exists)
        let search = input("copy.guidance.5d02c355dcc5"); search.click()
        search.typeText("UNDATED")
        XCTAssertEqual(search.value as? String, "UNDATED")
        mode("wishes")
        XCTAssertTrue(button("plans.action.addWishes").waitForExistence(timeout: 5))
        mode("tasks")
        XCTAssertEqual(input("copy.guidance.5d02c355dcc5").value as? String, "UNDATED")
        link("nav.home").click()
        containingButton(Copy.text("plans.filter.pending", language: .chinese)).click()
        let pending = app.radioGroups[Copy.text("plans.filter.label", language: .chinese)].radioButtons[Copy.text("plans.filter.pending", language: .chinese)]
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1' OR value == 1"), object: pending)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        XCTAssertFalse(app.radioGroups[Copy.text("plans.filter.label", language: .chinese)].radioButtons["Upcoming"].exists)
        XCTAssertEqual(input("copy.guidance.5d02c355dcc5").value as? String, "")
        try screenshot("plans-unified-populated-light")
        link("nav.home").click()
        containingButton(Copy.text("copy.status.cad05cf5be73", language: .chinese)).click()
        XCTAssertTrue(button("plans.action.addWishes").waitForExistence(timeout: 5))
    }
    func testUnifiedPlansDarkCompact() throws {
        launch(page: "tasks", populated: true, dark: true, reduce: true, compact: true)
        let filters = app.radioGroups[Copy.text("plans.filter.label", language: .chinese)]
        XCTAssertEqual(filters.radioButtons.count, 2)
        XCTAssertFalse(filters.radioButtons["Upcoming"].exists)
        XCTAssertTrue(button("copy.action.718e58cc20d6").waitForExistence(timeout: 8))
        XCTAssertTrue(button("copy.action.718e58cc20d6").isHittable)
        XCTAssertTrue(taskButton("OVERDUE_FIXTURE").exists)
        XCTAssertTrue(taskButton("FUTURE_FIXTURE").exists)
        XCTAssertTrue(taskButton("UNDATED_FIXTURE").exists)
        try screenshot("plans-unified-populated-dark-compact-reduced")
        filter("Completed")
        XCTAssertFalse(button("copy.action.718e58cc20d6").exists)
        XCTAssertTrue(taskButton("整理书架").exists)
        try screenshot("plans-completed-dark-compact-reduced")
    }
    func testWishLedgerDetailUsesExistingActions() {
        launch(page: "wishes", populated: true)
        XCTAssertTrue(app.staticTexts["2026-10-09"].exists)
        XCTAssertTrue(app.staticTexts[Copy.text("copy.status.47ada653c100", language: .chinese)].exists)
        XCTAssertEqual(app.buttons.matching(localized("plans.action.addWishes")).count, 1)
        let record = grantRecord
        XCTAssertTrue(record.isHittable); record.click()
        XCTAssertTrue(button("copy.action.3fd47edce45b").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["一起看日落"].exists)
        XCTAssertTrue(button("copy.action.3fd47edce45b").isHittable)
        button("copy.action.3fd47edce45b").click()
        XCTAssertEqual(app.sheets.count, 0)
    }
    func testCompactLayoutAndReduceMotion() throws {
        launch(page: "tasks", populated: true, reduce: true, compact: true)
        XCTAssertTrue(button("copy.action.718e58cc20d6").waitForExistence(timeout: 8))
        XCTAssertTrue(button("copy.action.718e58cc20d6").isHittable)
        XCTAssertTrue(app.radioGroups[Copy.text("plans.filter.label", language: .chinese)].radioButtons[Copy.text("plans.filter.pending", language: .chinese)].isHittable)
        XCTAssertTrue(input("copy.guidance.5d02c355dcc5").isHittable)
        try screenshot("tasks-populated-light-compact-reduced")
        button("copy.action.718e58cc20d6").click()
        XCTAssertTrue(button("copy.action.2cd0f3be8738").waitForExistence(timeout: 5))
        XCTAssertTrue(button("copy.action.a3030bf8f16d").isHittable)
        button("copy.action.2cd0f3be8738").click()
        launch(page: "wishes", populated: true, dark: true, reduce: true, compact: true)
        XCTAssertTrue(button("plans.action.addWishes").isHittable)
        try screenshot("wishes-populated-dark-compact-reduced")
        grantRecord.click()
        XCTAssertTrue(button("copy.action.3fd47edce45b").waitForExistence(timeout: 5))
        XCTAssertTrue(button("copy.action.3fd47edce45b").isHittable)
        button("copy.action.3fd47edce45b").click()
        for dark in [false, true] {
            launch(page: "home", populated: true, dark: dark, reduce: true, compact: true)
            XCTAssertTrue(containingButton(Copy.text("plans.filter.pending", language: .chinese)).isHittable)
            try screenshot("home-populated-\(dark ? "dark" : "light")-compact-reduced")
        }
    }
    func testTaskActionAndClosableSheet() {
        launch(page: "tasks")
        button("copy.action.718e58cc20d6").click()
        let title = input("copy.guidance.c3405f8c7d9d"); XCTAssertTrue(title.waitForExistence(timeout: 5)); title.click(); title.typeText("UI_BEHAVIOR_TASK"); app.textViews.matching(localized("copy.guidance.daede9881787")).firstMatch.click()
        XCTAssertEqual(title.value as? String, "UI_BEHAVIOR_TASK")
        let save = button("copy.action.a3030bf8f16d")
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        XCTAssertTrue(save.isHittable, "Save must be reachable in the task sheet")
        save.click()
        XCTAssertTrue(containingButton("UI_BEHAVIOR_TASK").waitForExistence(timeout: 5))
        button("copy.action.718e58cc20d6").click(); XCTAssertTrue(button("copy.action.2cd0f3be8738").waitForExistence(timeout: 5)); button("copy.action.2cd0f3be8738").click()
        XCTAssertFalse(input("copy.guidance.c3405f8c7d9d").exists)
    }
    func testMenuGiftEditorAndEmptySubmission() {
        launch()
        app.typeKey("l", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.textViews["gift.textInput"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["gift.send"].isEnabled)
        XCTAssertTrue(app.buttons["gift.editor.close"].isHittable); app.buttons["gift.editor.close"].click()
        XCTAssertFalse(app.textViews["gift.textInput"].exists)
    }
    func testSealedGiftPrivacyAndOneAutomaticModal() {
        launch(page: "reveal", populated: true)
        XCTAssertTrue(giftSlider.waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["PRIVATE_FIXTURE_GIFT_CONTENT"].exists)
        XCTAssertFalse(app.buttons["gift.savePhoto"].exists)
        XCTAssertFalse(app.buttons["audio.playPause"].exists)
        openGift()
        XCTAssertTrue(app.staticTexts["gift.privateText"].waitForExistence(timeout: 5))
        let savePhoto = app.buttons["gift.savePhoto"]
        if !savePhoto.isHittable { app.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -500) }
        XCTAssertTrue(savePhoto.isHittable)
        app.buttons["gift.received"].click()
        XCTAssertFalse(giftSlider.exists)
        XCTAssertEqual(app.sheets.count, 0)
    }
    private func openHistory() {
        app.typeKey("l", modifierFlags: [.command, .option])
        XCTAssertTrue(app.buttons["gift.history.close"].waitForExistence(timeout: 5))
    }
    func testSendPendingSyncQuotaAndManualHistory() {
        launch(page: "gifts", populated: true)
        let send = app.buttons["gift.send"]
        if !send.isHittable { app.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -500) }
        XCTAssertTrue(send.isEnabled); send.click()
        XCTAssertFalse(app.textViews["gift.textInput"].exists)
        openHistory()
        XCTAssertTrue(app.staticTexts["Pending Sync"].exists)
        XCTAssertFalse(app.staticTexts["Delivered"].exists)
        app.buttons["gift.history.close"].click()
        app.typeKey("l", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.textViews["gift.textInput"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["gift.send"].isEnabled)
        app.buttons["gift.editor.close"].click()
    }
    func testCachedRevealOnceRestartHistoryAndOriginalSavePanel() throws {
        executionTimeAllowance = 60
        launch(page: "reveal", populated: true)
        let destination = root.appendingPathComponent("user-export")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: destination) }
        openGift()
        XCTAssertTrue(app.buttons["audio.playPause"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["audio.playPause"].label.contains("Play") || app.buttons["audio.playPause"].label.contains("播放"))
        let save = app.buttons["gift.savePhoto"]
        if !save.isHittable { app.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -500) }
        save.click()
        let nativeSave = app.dialogs["save-panel"].buttons["OKButton"]
        XCTAssertTrue(nativeSave.waitForExistence(timeout: 5)); nativeSave.click()
        let output = destination.appendingPathComponent("fixture-photo.png")
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in FileManager.default.fileExists(atPath: output.path) }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 8), .completed)
        // The importer fixture source has identical bytes; compare with the verified receiver original too.
        let originals = try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("media/assets"), includingPropertiesForKeys: nil).map { $0.appendingPathComponent("original.png") }.filter { FileManager.default.fileExists(atPath: $0.path) }
        XCTAssertEqual(originals.count, 1)
        XCTAssertEqual(SHA256.hash(data: try Data(contentsOf: output)), SHA256.hash(data: try Data(contentsOf: originals[0])))
        app.buttons["gift.received"].click()
        app.terminate(); app.launch(); reopenQAHost(); app.activate()
        XCTAssertTrue(app.descendants(matching: .any)["nav.home"].waitForExistence(timeout: 10))
        XCTAssertFalse(giftSlider.exists)
        openHistory()
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'gift.history.open.'")).firstMatch.click()
        XCTAssertTrue(giftSlider.waitForExistence(timeout: 5))
        app.buttons["gift.close"].click()
    }
    func testSnapshotMatrix() throws {
        for page in ["home", "tasks", "completed", "wishes", "gifts", "settings"] {
            for populated in [false, true] {
                for dark in [false, true] {
                    let name = "\(page)-\(populated ? "populated" : "empty")-\(dark ? "dark" : "light")-disconnected"
                    launch(page: page, populated: populated, dark: dark, reduce: true, name: name)
                    if page == "gifts" { XCTAssertTrue(app.textViews["gift.textInput"].waitForExistence(timeout: 8)) }
                    try screenshot(name)
                }
            }
        }
        for dark in [false, true] {
            for reduce in [false, true] {
                let name = "reveal-\(dark ? "dark" : "light")-\(reduce ? "reduced" : "normal")"
                launch(page: "reveal", populated: true, dark: dark, reduce: reduce, name: name)
                XCTAssertTrue(giftSlider.waitForExistence(timeout: 8))
                try screenshot(name + "-sealed")
                openGift()
                XCTAssertTrue(app.buttons["gift.received"].waitForExistence(timeout: 5))
                try screenshot(name + "-opened")
            }
        }
    }
    func testOurStoryNotImplemented() throws { throw XCTSkip("Our Story is absent; no placeholder screenshot is accepted.") }
    func testVisualTransientSurfaces() throws {
        // Narrow reproduction for capture timing/material differences; no
        // new product behavior and no mutation of approved reference images.
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            launch(page: "bills", dark: dark, reduce: true, compact: true)
            app.buttons["finance.new"].click()
            XCTAssertTrue(app.textFields["finance.bill.title"].waitForExistence(timeout: 5))
            currencyTrigger.click()
            XCTAssertTrue(currencySearch.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            try screenshot("currency-picker-\(mode)-compact-reduced")
            launch(page: "reveal", populated: true, dark: dark, reduce: false)
            XCTAssertTrue(giftSlider.waitForExistence(timeout: 8))
            openGift()
            XCTAssertTrue(app.buttons["gift.received"].waitForExistence(timeout: 5))
            try screenshot("reveal-\(mode)-normal-opened")
            XCTAssertTrue(app.buttons["gift.received"].isHittable)
        }
    }
    private func financeTab(_ name: String) {
        let control = app.radioGroups["finance.tabs"]
        XCTAssertTrue(control.waitForExistence(timeout: 8))
        control.radioButtons[name].click()
    }
    func testFinanceTabsSingleEditorAndCurrencyValidation() throws {
        launch(page: "reserves")
        XCTAssertTrue(app.descendants(matching: .any)["nav.finances"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "finance.new").count, 1)
        XCTAssertTrue(app.descendants(matching: .any)["finance.empty"].waitForExistence(timeout: 5))
        financeTab("Expenses")
        app.buttons["finance.new"].click()
        let title = app.textFields["finance.expense.title"], original = app.textFields["finance.amount.original"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.click(); title.typeText("UI_FINANCE_EXPENSE")
        original.click(); original.typeText("218.01")
        currencyTrigger.click()
        XCTAssertTrue(currencySearch.waitForExistence(timeout: 5))
        enterCommittedSearch("USD")
        // Filtering moves USD to a different row. XCTest idle does not imply
        // that SwiftUI's next layout/snapshot is committed; wait for the real
        // result set before resolving a coordinate for the row.
        let filtered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: currencyOption("CNY"))
        XCTAssertEqual(XCTWaiter.wait(for: [filtered], timeout: 5), .completed)
        try screenshot("currency-search-before-click")
        app.buttons["finance.currency.USD"].click()
        try screenshot("currency-search-after-click")
        let debug = XCTAttachment(string: app.debugDescription); debug.name = "currency-click-hierarchy"; debug.lifetime = .keepAlways; add(debug)
        XCTAssertFalse(currencySearch.exists, "Currency row center must activate selection and close the popover")
        // macOS SwiftUI can expose an empty TextField's prompt as its AX value
        // without setting AXPlaceholderValue. Wait for the data-bound change;
        // accept only the actual prompt, never arbitrary nonempty text.
        let cleared = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '' OR value == placeholderValue OR value == '原币金额'"), object: original)
        XCTAssertEqual(XCTWaiter.wait(for: [cleared], timeout: 5), .completed, "Currency change left original value: \(String(describing: original.value)), placeholder: \(String(describing: original.placeholderValue))")
        app.buttons["finance.save"].click()
        XCTAssertTrue(app.staticTexts["finance.editor.error"].waitForExistence(timeout: 5))
        original.click(); original.typeText("10")
        app.textFields["finance.amount.cny"].click(); app.textFields["finance.amount.cny"].typeText("70.05")
        app.buttons["finance.save"].click()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'finance.expense.open.' AND label CONTAINS 'UI_FINANCE_EXPENSE'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["finance.save"].exists)
        financeTab("Recurring Bills")
        XCTAssertTrue(app.descendants(matching: .any)["finance.empty"].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'finance.reminder.'")).firstMatch.exists)
        app.buttons["finance.new"].click()
        XCTAssertTrue(app.textFields["finance.bill.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["finance.dayWheel"].exists)
        button("copy.action.2cd0f3be8738").click()
        XCTAssertTrue(app.buttons["finance.new"].isHittable)
    }
    func testFinanceProvisionalConfirmationAndSettings() throws {
        launch(page: "expenses", populated: true, reduce: true)
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'finance.expense.open.' AND label CONTAINS 'FINANCE_PROVISIONAL_FIXTURE'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        row.click()
        XCTAssertTrue(app.buttons["finance.review.correct"].waitForExistence(timeout: 5))
        let correct = app.buttons["finance.review.correct"]
        for _ in 0..<4 where !correct.isHittable {
            app.sheets.firstMatch.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -180)
        }
        XCTAssertTrue(correct.isHittable, "Reconciliation action must be visible after scrolling the native form")
        correct.click()
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 0"), object: app.sheets)
        XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 5), .completed, "Successful reconciliation must close the editor")
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.click()
        XCTAssertFalse(app.buttons["finance.review.correct"].exists)
        button("copy.action.2cd0f3be8738").click()
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'finance.expense.open.' AND label CONTAINS 'FINANCE_PROVISIONAL_FIXTURE'")).count, 1)
        app.buttons["finance.settings"].click()
        XCTAssertTrue(app.buttons["finance.save"].waitForExistence(timeout: 5)); button("copy.action.2cd0f3be8738").click()
        XCTAssertFalse(app.buttons["finance.save"].exists)
        try screenshot("expenses-confirmed-light-reduced")
    }
    func testFinanceSnapshotMatrix() throws {
        for page in ["reserves", "expenses", "bills", "finance-settings"] {
            for populated in [false, true] {
                for dark in [false, true] {
                    let name = "\(page)-\(populated ? "populated" : "empty")-\(dark ? "dark" : "light")-disconnected"
                    launch(page: page, populated: populated, dark: dark, reduce: true, name: name)
                    if page == "finance-settings" { XCTAssertTrue(app.buttons["finance.save"].waitForExistence(timeout: 8)) }
                    else { XCTAssertTrue(app.radioGroups["finance.tabs"].waitForExistence(timeout: 8)) }
                    try screenshot(name)
                }
            }
        }
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            for page in ["reserves", "expenses", "bills"] {
                let name = "\(page)-populated-\(mode)-compact-reduced"
                launch(page: page, populated: true, dark: dark, reduce: true, compact: true, name: name)
                XCTAssertTrue(app.buttons["finance.new"].isHittable)
                XCTAssertTrue(app.radioGroups["finance.tabs"].radioButtons["Recurring Bills"].isHittable)
                try screenshot(name)
            }
            app.buttons["finance.new"].click()
            XCTAssertTrue(app.textFields["finance.bill.title"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["finance.save"].isHittable)
            XCTAssertTrue(button("copy.action.2cd0f3be8738").isHittable)
            try screenshot("bill-editor-\(mode)-compact-reduced")
            currencyTrigger.click()
            XCTAssertTrue(currencySearch.waitForExistence(timeout: 5))
            try screenshot("currency-picker-\(mode)-compact-reduced")
            enterCommittedSearch("JPY")
            let filtered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: currencyOption("CNY"))
            XCTAssertEqual(XCTWaiter.wait(for: [filtered], timeout: 5), .completed)
            XCTAssertTrue(currencyOption("JPY").isHittable)
            // Resolve a fresh identifier query after the input UI settles.
            currencyOption("JPY").click()
            XCTAssertFalse(currencySearch.exists)
            XCTAssertTrue(currencyTrigger.label.contains("JPY"))
            button("copy.action.2cd0f3be8738").click()
            XCTAssertEqual(app.sheets.count, 0)

            launch(page: "finance-settings", populated: true, dark: dark, reduce: true, compact: true)
            XCTAssertTrue(app.buttons["finance.save"].waitForExistence(timeout: 5))
            app.radioGroups["finance.cycle.scope"].radioButtons["我的周期"].click()
            let day = app.buttons.matching(identifier: "finance.day.15").firstMatch
            let centered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: day)
            XCTAssertEqual(XCTWaiter.wait(for: [centered], timeout: 5), .completed, "Personal cycle must center its persisted day 15")
            XCTAssertTrue(app.buttons["finance.save"].isHittable)
            try screenshot("finance-settings-personal-\(mode)-compact-reduced")
            button("copy.action.2cd0f3be8738").click()
            XCTAssertEqual(app.sheets.count, 0)
        }
    }
}
