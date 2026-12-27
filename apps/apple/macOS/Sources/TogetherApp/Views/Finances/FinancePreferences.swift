import Foundation
import TogetherCore

extension FinanceEditorSession {
    func loadSettings() {
        configure("settings", "finance.action.settings")
        let shared = baseline.settings(for: nil, fallbackTimeZone: zone)
        let own = baseline.settings(for: me, fallbackTimeZone: zone)
        page.values = ["scope": "shared", "sharedDay": String(shared.cycleStartDay), "personalDay": String(own.cycleStartDay),
                       "sharedZone": shared.timeZoneIdentifier, "personalZone": own.timeZoneIdentifier,
                       "salaryEnabled": String(own.salaryDay != nil), "salaryDay": String(own.salaryDay ?? 1),
                       "planEnabled": String(own.plannedDepositDay != nil), "planDay": String(own.plannedDepositDay ?? 1),
                       "notifications": String(model.localDefaults.bool(forKey: "financeSystemNotifications"))]
        refreshCards()
    }
    func refreshCards() {
        page.rows = engine.visiblePaymentMethods.map {
            ["id": $0.id.uuidString, "editable": String($0.ownerId == me),
             "title": Copy.format("finance.format.detail", $0.name, $0.lastFour),
             "detail": Copy.format("finance.format.detail", $0.bankName, model.name($0.holderId))]
        }
    }
    func loadCard(_ id: UUID?) {
        card = engine.visiblePaymentMethods.first { $0.id == id && $0.ownerId == me }
        configure("card", "finance.cards.title", id)
        if id != nil && card == nil { page.error = Copy.userError(FinanceError.missingRecord); return }
        page.options = ["holder": members, "currency": currencies,
                        "kind": PaymentCardKind.allCases.map { option($0.rawValue, Copy.text("finance.cards." + $0.rawValue)) }]
        page.values = ["name": card?.name ?? "", "bank": card?.bankName ?? "", "holder": (card?.holderId ?? me).uuidString,
                       "kind": card?.cardKind.rawValue ?? "debit", "lastFour": card?.lastFour ?? "",
                       "hasCurrency": String(card?.currencyCode != nil), "currency": card?.currencyCode ?? "CNY",
                       "shared": String(card?.isShared ?? false)]
    }
    func saveCard(_ form: Fields) throws {
        guard let holder = try optionalID(form["holder"]), engine.context.members.contains(holder),
              let kind = PaymentCardKind(rawValue: form["kind"] ?? ""), !page.editing || card != nil else { throw FinanceError.invalidCard }
        if let card, !engine.visiblePaymentMethods.contains(card) { throw FinanceError.recordChanged }
        let value = PaymentMethodProfile(id: card?.id ?? UUID(), ownerId: me, holderId: holder, bankName: form["bank"] ?? "",
            name: form["name"] ?? "", cardKind: kind, lastFour: form["lastFour"] ?? "",
            currencyCode: form["hasCurrency"] == "true" ? form["currency"] : nil, isShared: form["shared"] == "true")
        guard value.isValid else { throw FinanceError.invalidCard }
        try engine.savePaymentMethod(value)
    }
    func monthDay(_ raw: String?) throws -> Int {
        guard let day = Int(raw ?? ""), (1...31).contains(day) else { throw FinanceError.invalidDate }
        return day
    }
    func settingsAction(_ action: String, _ form: Fields) throws {
        if action == "card" || action == "removeCard" {
            let id = try optionalID(form["value"])
            if let id, !engine.visiblePaymentMethods.contains(where: { $0.id == id && $0.ownerId == me }) { throw FinanceError.invalidCard }
            if action == "removeCard" {
                guard let id else { throw FinanceError.invalidCard }
                try engine.deletePaymentMethod(id)
                refreshCards()
            } else {
                var draft = page
                for key in page.values.keys { if let value = form[key] { draft.values[key] = value } }
                parent = draft
                page = Page()
                loadCard(id)
            }
            return
        }
        guard action == "save" else { return }
        let sharedDay = try monthDay(form["sharedDay"]), personalDay = try monthDay(form["personalDay"])
        let salary = form["salaryEnabled"] == "true" ? try monthDay(form["salaryDay"]) : nil
        let planned = form["planEnabled"] == "true" ? try monthDay(form["planDay"]) : nil
        let sharedZone = form["sharedZone"] ?? "", personalZone = form["personalZone"] ?? ""
        _ = try FinancialCalendar.calendar(sharedZone)
        _ = try FinancialCalendar.calendar(personalZone)
        let enabled = form["notifications"] == "true"
        let key = "financeSystemNotifications"
        func commit() throws {
            try engine.setFinanceSettings(owner: nil, startDay: sharedDay, timeZone: sharedZone, salaryDay: nil,
                plannedDepositDay: nil, editingBaseline: baseline.settings(for: nil, fallbackTimeZone: zone))
            try engine.setFinanceSettings(owner: me, startDay: personalDay, timeZone: personalZone, salaryDay: salary,
                plannedDepositDay: planned, editingBaseline: baseline.settings(for: me, fallbackTimeZone: zone))
            model.localDefaults.set(enabled, forKey: key)
            model.refreshFinancialState()
            finish()
        }
        guard enabled && !model.localDefaults.bool(forKey: key) else { try commit(); return }
        page.busy = true
        Task { @MainActor in
            defer { page.busy = false }
            do {
                let allowed = try await FinanceNotificationScheduler.requestPermission()
                guard model.sheet?.id == sheet.id, page.token == form["token"] else { return }
                guard allowed else { page.error = Copy.text("finance.notifications.denied"); return }
                try commit()
            } catch { page.error = Copy.userError(error) }
        }
    }
}
