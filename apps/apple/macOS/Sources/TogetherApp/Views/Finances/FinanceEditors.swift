import SwiftUI
import TogetherCore

struct FinanceSheetView: View {
    @StateObject private var editor: FinanceEditorSession
    init(model: ApplicationModel, sheet: FinanceSheet) {
        _editor = StateObject(wrappedValue: FinanceEditorSession(model, sheet))
    }
    var body: some View {
        TogetherWebView(page: editor.page, draftToken: editor.page.token, perform: editor.handle)
            .togetherSheetSize(width: 625, height: 620)
    }
}

/// A sheet owns its original ledger snapshot. A preview never writes to the repository.
@MainActor final class FinanceEditorSession: ObservableObject {
    typealias Fields = [String: String]
    struct Page: Encodable {
        let kind = "financeEditor"
        let token = UUID().uuidString
        var type = "", title = ""
        var editing = false, busy = false
        var values = Fields(), options: [String: [Fields]] = [:]
        var details = [String](), rows = [Fields]()
        var preview = [String](), revision = "", error = ""
    }

    let model: ApplicationModel
    let sheet: FinanceSheet
    let baseline: FinanceSnapshot
    let today: CivilDate
    let me: UUID
    var engine: ReplicaEngine { model.engine }
    var zone: String { engine.sharedSpace.timeZoneIdentifier }
    @Published var page = Page()
    var parent: Page?
    var card: PaymentMethodProfile?
    private var occurrence: RecurringBillOccurrence?

    init(_ model: ApplicationModel, _ sheet: FinanceSheet) {
        self.model = model
        self.sheet = sheet
        baseline = model.engine.snapshot.finance
        me = model.engine.identity.descriptor.userId
        let zone = model.engine.sharedSpace.timeZoneIdentifier
        today = CivilDate(model.currentDate, timeZone: TimeZone(identifier: zone) ?? .current)
        var amount: FinanceAmount?, payment: FinancePayment?
        switch sheet {
        case .deposit(let id, let opening):
            let entry = id.flatMap { baseline.reserves[$0] }
            configure(opening ? "opening" : "deposit", opening ? "finance.reserves.opening" : "finance.action.new.reserves", id)
            amount = entry?.amount
            page.values = ["date": (entry?.depositDate ?? today).iso, "member": (entry?.depositedBy ?? me).uuidString, "notes": entry?.notes ?? ""]
            if !opening { page.options["member"] = members }
        case .expense(let id):
            let entry = id.flatMap { baseline.expenses[$0] }
            configure("expense", id == nil ? "finance.action.new.expenses" : "finance.expenses.edit", id)
            amount = entry?.amount
            payment = entry?.payment
            page.values = ["date": (entry?.occurredOn ?? today).iso, "title": entry?.title ?? "",
                           "category": entry?.category ?? "", "notes": entry?.notes ?? "", "event": entry?.dateEventId?.uuidString ?? ""]
            let events = baseline.dateEvents.values.filter { $0.deletedAt == nil || $0.id == entry?.dateEventId }.sorted { $0.date > $1.date }
            page.options["event"] = [option("", Copy.text("finance.source.standalone"))] + events.map {
                option($0.id.uuidString, Copy.format("finance.format.detail", $0.title, $0.date.iso))
            }
            if let entry {
                page.values["status"] = entry.status.rawValue
                page.details.append(Copy.text("finance.status." + entry.status.rawValue))
                if entry.recurringBillId != nil {
                    page.values["fixedDate"] = "true"
                    page.details.append(Copy.text("finance.expenses.occurrenceGuidance"))
                }
            }
        case .bill(let id):
            configure("bill", id == nil ? "finance.action.new.bills" : "finance.bill.editDefaults", id)
            let bill = id.flatMap { baseline.bills[$0] }
            if let bill {
                let next = FinanceMonth(model.currentDate, timeZone: bill.timeZoneIdentifier).next
                occurrence = try? baseline.occurrence(bill, month: next)
                page.details = [Copy.text("finance.bill.nextMonthGuidance"), Copy.format("finance.bill.monthlyDay", String(bill.recurrenceDay))]
                for entry in baseline.revisions.values.sorted(by: { $0.order > $1.order })
                where entry.billId == bill.id && (entry.amount != nil || entry.payment != nil) {
                    var line = [entry.effectiveMonth.iso]
                    if let value = entry.amount { line.append(FinanceMoney.display(value.finalCNYMinor)) }
                    if let pay = entry.payment { line.append(model.financialPaymentName(pay)) }
                    page.details.append(line.joined(separator: " · "))
                }
            }
            amount = occurrence?.amount ?? bill?.defaultAmount
            payment = occurrence?.payment ?? bill?.defaultPayment
            let parts = (try? FinancialCalendar.calendar(zone))?.dateComponents([.hour,.minute], from: model.currentDate)
            page.values = ["title": bill?.title ?? "", "category": bill?.category ?? "", "zone": zone, "day": "1",
                           "start": today.iso, "time": String(format: "%02d:%02d", parts?.hour ?? 0, parts?.minute ?? 0)]
        case .occurrence(let id, let month):
            configure("occurrence", "finance.bill.editOccurrence", id)
            if let bill = baseline.bills[id] {
                occurrence = try? baseline.occurrence(bill, month: month)
                amount = occurrence?.amount
                payment = occurrence?.payment
                page.details = [bill.title + " · " + month.iso, Copy.text("finance.expenses.occurrenceGuidance")]
            }
        case .dateEvent(let id):
            configure("event", "finance.events.title", id)
            let event = id.flatMap { baseline.dateEvents[$0] }
            page.values = ["date": (event?.date ?? today).iso, "title": event?.title ?? "", "notes": event?.notes ?? ""]
            if let id {
                page.details = baseline.expenses.values.filter { $0.dateEventId == id }.sorted { $0.occurredOn > $1.occurredOn }
                    .map { $0.title + " · " + FinanceMoney.display($0.amount.finalCNYMinor) }
            }
            return
        case .changes: loadHistory(); return
        case .settings: loadSettings(); return
        case .card(let id): loadCard(id); return
        }
        let draft = FinanceAmountDraft(amount, now: model.currentDate)
        page.values.merge(["currency": draft.currency, "original": draft.original, "actualCNY": draft.actualCNY, "rate": draft.rate,
                           "source": draft.rateSource, "quoted": CivilDate(draft.rateDate, timeZone: TimeZone(secondsFromGMT: 0)!).iso]) { _, new in new }
        page.options["currency"] = currencies
        if case .deposit = sheet { return }
        page.values["payment"] = payment.map { RelativeFinancePayment($0, me: me).rawValue } ?? "reserves"
        page.values["cardId"] = payment?.paymentMethodId?.uuidString ?? ""
        page.options["payment"] = RelativeFinancePayment.allCases.filter { engine.context.peer != nil || ![.partner,.aa].contains($0) }
            .map { option($0.rawValue, $0.title) }
        let cards = engine.visiblePaymentMethods
        if !cards.isEmpty {
            page.options["cardId"] = [option("", Copy.text("finance.cards.none"))] + cards.map {
                option($0.id.uuidString, Copy.format("finance.format.detail", $0.name, $0.lastFour))
            }
        }
    }

    func configure(_ type: String, _ key: String, _ id: UUID? = nil) {
        page.type = type
        page.title = Copy.text(key)
        page.editing = id != nil
    }
    func option(_ value: String, _ label: String) -> Fields { ["value": value, "label": label] }
    var members: [Fields] { engine.context.members.sorted { $0.uuidString < $1.uuidString }.map { option($0.uuidString, model.name($0)) } }
    var currencies: [Fields] { FinanceCurrency.supported.map { option($0.code, $0.symbol + " " + $0.code + " · " + $0.name) } }

    private func amount(_ form: Fields) throws -> FinanceAmount {
        var draft = FinanceAmountDraft()
        draft.currency = form["currency"] ?? ""
        draft.original = form["original"] ?? ""
        if draft.currency != "CNY" {
            draft.actualCNY = form["actualCNY"] ?? ""
            draft.rate = form["rate"] ?? ""
            draft.rateSource = form["source"] ?? ""
            if !draft.rate.isEmpty {
                draft.rateDate = try FinancialCalendar.instant(day(form["quoted"]), timeZone: "Etc/UTC")
            }
        }
        return try draft.amount()
    }
    private func day(_ raw: String?) throws -> CivilDate {
        guard let raw, let day = CivilDate(iso: raw), day.iso == raw else { throw FinanceError.invalidDate }
        return day
    }
    private func payment(_ form: Fields) throws -> FinancePayment {
        guard let method = RelativeFinancePayment(rawValue: form["payment"] ?? "") else { throw FinanceError.invalidPayment }
        let id = try optionalID(form["cardId"])
        if let id, id.uuidString != page.values["cardId"], !engine.visiblePaymentMethods.contains(where: { $0.id == id }) {
            throw FinanceError.invalidCard
        }
        return try method.payment(model: model, cardId: id)
    }
    func optionalID(_ raw: String?) throws -> UUID? {
        guard let raw, !raw.isEmpty else { return nil }
        guard let id = UUID(uuidString: raw) else { throw FinanceError.invalidRecord }
        return id
    }
    private func preview(_ form: Fields) -> [String] {
        guard let amount = try? amount(form) else { return [] }
        let total = FinanceMoney.display(amount.finalCNYMinor)
        guard form["payment"] == "aa", let pay = try? payment(form) else { return [total] }
        let half = NSDecimalNumber(decimal: Decimal(amount.finalCNYMinor) / 200).stringValue
        return [Copy.format("finance.aa.formula", total, half)] + pay.allocations(amount: amount).map {
            model.name($0.userId) + " · " + FinanceMoney.display($0.cnyMinor)
        }
    }

    func handle(_ form: Fields) {
        guard model.sheet?.id == sheet.id, form["token"] == page.token, !page.busy, let action = form["action"] else { return }
        do {
            if action == "cancel" { finish(); return }
            if action == "preview", page.options["currency"] != nil, page.type != "card" {
                page.preview = preview(form)
                page.revision = form["revision"] ?? ""
                return
            }
            if page.type == "settings" { try settingsAction(action, form); return }
            if page.type == "card" {
                guard action == "save" else { return }
                try saveCard(form)
            } else if action == "save" {
                try save(form)
            } else {
                try review(action, form)
            }
            finish()
        } catch { page.error = Copy.userError(error) }
    }

    func finish() {
        if let parent {
            page = parent
            self.parent = nil
            card = nil
            refreshCards()
        } else { model.dismissSheet() }
    }

    private func review(_ action: String, _ form: Fields) throws {
        switch sheet {
        case .expense(let id?):
            guard let entry = engine.snapshot.finance.expenses[id], entry == baseline.expenses[id], entry.deletedAt == nil else { throw FinanceError.recordChanged }
            if action == "delete" { try engine.deleteFinance(id, type: .expense); return }
            guard action == "skip" || (action == "reconcile" && entry.status == .provisional) else { throw FinanceError.invalidRecord }
            if action == "reconcile" {
                guard try amount(form) == entry.amount, try payment(form) == entry.payment else { throw FinanceError.recordChanged }
            }
            try engine.reviewExpense(id, status: action == "skip" ? .skipped : .reconciled)
        case .dateEvent(let id?) where action == "delete":
            guard let event = baseline.dateEvents[id], event == engine.snapshot.finance.dateEvents[id] else { throw FinanceError.recordChanged }
            try engine.deleteFinance(id, type: .dateEvent)
        default: throw FinanceError.invalidRecord
        }
    }

    private func save(_ form: Fields) throws {
        let title = form["title"] ?? "", notes = form["notes"] ?? "", category = form["category"] ?? ""
        switch sheet {
        case .deposit(let id, let opening):
            let value = try amount(form), date = try day(form["date"])
            if opening { try engine.setOpeningBalance(value, on: date); return }
            guard let user = try optionalID(form["member"]), engine.context.members.contains(user) else { throw FinanceError.invalidRecord }
            if let id { try engine.editDeposit(id, amount: value, by: user, on: date, notes: notes, editingBaseline: baseline.reserves[id]) }
            else { try engine.deposit(value, by: user, on: date, notes: notes) }
        case .expense(let id):
            let value = try amount(form), pay = try payment(form), date = try day(form["date"]), event = try optionalID(form["event"])
            if let id {
                guard let old = baseline.expenses[id], old.recurringBillId == nil || old.occurredOn == date else { throw FinanceError.invalidDate }
                try engine.editExpense(id, title: title, amount: value, payment: pay, on: date, category: category, notes: notes,
                                       dateEventId: event, reviewed: old.status == .provisional && old.recurringBillId != nil, editingBaseline: old)
            } else { try engine.createExpense(title: title, amount: value, payment: pay, on: date, category: category, notes: notes, dateEventId: event) }
        case .bill(let id):
            let value = try amount(form), pay = try payment(form)
            if let id {
                guard let occurrence else { throw FinanceError.missingRecord }
                try engine.editBillTitle(id, title: title, category: category, editingBaseline: baseline.bills[id])
                if value != occurrence.amount || pay != occurrence.payment {
                    try engine.reviseBillDefaults(id, amount: value != occurrence.amount ? value : nil, payment: pay != occurrence.payment ? pay : nil)
                }
            } else {
                let zone = form["zone"] ?? ""
                _ = try FinancialCalendar.calendar(zone)
                let start = form["customStart"] == "true" ? try day(form["start"]) : nil
                var minute: Int?
                if form["specificTime"] == "true" {
                    let parts = (form["time"] ?? "").split(separator: ":", omittingEmptySubsequences: false)
                    guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]), (0...23).contains(h), (0...59).contains(m) else { throw FinanceError.invalidDate }
                    minute = h * 60 + m
                }
                try engine.createRecurringBill(title: title, amount: value, payment: pay, day: monthDay(form["day"]), timeZone: zone,
                    startMonth: start.map { FinanceMonth(year: $0.year, month: $0.month) }, minuteOfDay: minute, category: category)
            }
        case .occurrence(let id, let month):
            guard let occurrence else { throw FinanceError.missingRecord }
            try engine.overrideBillOccurrence(id, month: month, amount: amount(form), payment: payment(form), editingBaseline: occurrence)
        case .dateEvent(let id):
            let date = try day(form["date"])
            if let id { try engine.editDateEvent(id, title: title, on: date, notes: notes) }
            else { try engine.createDateEvent(title: title, on: date, notes: notes) }
        default: throw FinanceError.invalidRecord
        }
    }
}
