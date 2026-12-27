import SwiftUI
import TogetherCore

@MainActor struct OurFinancesView {
    let model: ApplicationModel
    var screen: TogetherWebView {
        let ledger = LedgerPresenter(model)
        return TogetherWebView(page: ledger.page(), perform: ledger.handle)
    }
}

/// Keeps amounts, calendars, filtering and the available commands on the native side.
@MainActor private final class LedgerPresenter {
    typealias Fields = [String: String]
    struct Row: Encodable {
        let id, title, detail, amount, status: String
        let action: String
        var menu: [String] = []
        var muted = false
    }
    struct Filter: Encodable {
        let action, label, value: String
        let options: [Fields]
    }
    struct Page: Encodable {
        let kind = "finance"
        let heading = Copy.text("finance.title")
        #if os(macOS)
        let desktop = true
        #endif
        let tab, empty, search: String
        var rows: [Row] = []
        var spending: [Row] = []
        var statistics: [Fields] = []
        var categories: [String] = []
        var cycles: [Fields] = []
        var filters: [Filter] = []
        var events: [Fields] = []
        var start, end, reminderTitle: String?
        var reminders: [Fields] = []
    }
    private let model: ApplicationModel
    private var finance: FinanceSnapshot { model.engine.snapshot.finance }
    private var zone: String { model.engine.sharedSpace.timeZoneIdentifier }
    init(_ model: ApplicationModel) { self.model = model }

    func page() -> Page {
        let tab = model.financeTab.rawValue
        var result = Page(tab: tab, empty: Copy.text("finance.empty." + tab), search: model.financialExpenseSearch)
        let notices = reminders
        if !notices.isEmpty {
            result.reminderTitle = Copy.format("finance.reminder.count", String(notices.count))
            result.reminders = notices.map(reminder)
        }
        func stat(_ key: String, _ value: Int64) {
            result.statistics.append(["label": Copy.text(key), "amount": FinanceMoney.display(value)])
        }
        if model.financeTab != .bills, let current = cycle(nil) { result.cycles.append(current) }
        switch model.financeTab {
        case .reserves:
            if let stats = try? finance.statistics() {
                stat("finance.balance.book", stats.bookBalance)
                stat("finance.balance.verified", stats.verifiedBalance)
                stat("finance.balance.provisional", stats.provisionalReservesAmount)
            }
            result.rows = finance.reserves.values.sorted {
                $0.depositDate == $1.depositDate ? $0.id.uuidString < $1.id.uuidString : $0.depositDate > $1.depositDate
            }.map { deposit in
                let opening = deposit.kind == .opening, revoked = deposit.deletedAt != nil
                let original = deposit.amount.currencyCode == "CNY" ? "" : FinanceMoney.display(deposit.amount.originalMinor, currency: deposit.amount.currencyCode)
                return Row(id: deposit.id.uuidString, title: opening ? Copy.text("finance.reserves.opening") : model.name(deposit.depositedBy),
                    detail: [deposit.depositDate.iso, deposit.notes, original].filter { !$0.isEmpty }.joined(separator: " · "),
                    amount: FinanceMoney.display(deposit.amount.finalCNYMinor), status: revoked ? Copy.text("finance.status.revoked") : "",
                    action: revoked ? "" : "deposit", menu: revoked || opening ? [] : ["revoke"], muted: revoked)
            }
            result.spending = finance.expenses.values.filter { $0.isEffective && $0.payment.kind == .reserves }
                .sorted { $0.occurredOn > $1.occurredOn }.prefix(4).map(expense)
        case .expenses:
            let selected = entries
            result.rows = selected.map(expense)
            var subset = finance
            subset.expenses = Dictionary(uniqueKeysWithValues: selected.map { ($0.id, $0) })
            if let stats = try? subset.statistics() {
                stat("finance.expenses.total", stats.totalExpenses)
                for id in model.engine.context.members.sorted(by: { $0.uuidString < $1.uuidString }) {
                    let role = model.engine.snapshot.profiles[id]?.role.displayName ?? Copy.text("status.member.other")
                    result.statistics.append(["label": model.name(id) + " · " + role, "amount": FinanceMoney.display(stats.personal[id] ?? 0)])
                }
                stat("finance.payment.reserves", stats.reservesSpent)
                result.categories = stats.categories.keys.sorted().map {
                    Copy.format("finance.format.detail", $0.isEmpty ? Copy.text("finance.category.none") : $0, FinanceMoney.display(stats.categories[$0] ?? 0))
                }
            }
            if let owner = model.financialRangeOwner, let personal = cycle(owner) { result.cycles.append(personal) }
            result.filters = filters
            if model.financialDateFilter == "range", let tz = TimeZone(identifier: zone) {
                result.start = CivilDate(model.financialRangeStart, timeZone: tz).iso
                result.end = CivilDate(model.financialRangeEnd, timeZone: tz).iso
            }
            result.events = finance.dateEvents.values.filter { $0.deletedAt == nil }.sorted { $0.date > $1.date }.map {
                ["id": $0.id.uuidString, "title": Copy.format("finance.format.detail", $0.title, $0.date.iso)]
            }
        case .bills:
            result.rows = finance.bills.values.sorted { $0.id.uuidString < $1.id.uuidString }.map { bill in
                let active = finance.isActive(bill, at: model.currentDate)
                let next = nextOccurrence(bill)
                let status = bill.deletedAt != nil ? "finance.status.terminated" : active ? "finance.status.active" : "finance.status.paused"
                let details = [Copy.format("finance.bill.monthlyDay", String(bill.recurrenceDay)), bill.timeZoneIdentifier, next?.date.iso].compactMap { $0 }
                return Row(id: bill.id.uuidString, title: bill.title, detail: details.joined(separator: " · "),
                    amount: next.map { FinanceMoney.display($0.amount.originalMinor, currency: $0.amount.currencyCode) } ?? "",
                    status: Copy.text(status), action: "bill", menu: bill.deletedAt == nil ? [active ? "pause" : "resume", "terminate"] : [], muted: !active)
            }
        }
        return result
    }

    private func expense(_ entry: ExpenseEntry) -> Row {
        let details = [entry.occurredOn.iso, model.financialPaymentName(entry.payment), entry.category]
        return Row(id: entry.id.uuidString, title: entry.title, detail: details.filter { !$0.isEmpty }.joined(separator: " · "),
            amount: FinanceMoney.display(entry.amount.finalCNYMinor),
            status: Copy.text(entry.deletedAt != nil ? "finance.status.deleted" : "finance.status." + entry.status.rawValue),
            action: "expense", muted: !entry.isEffective)
    }

    private func cycle(_ ownerId: UUID?) -> Fields? {
        let setting = finance.settings(for: ownerId, fallbackTimeZone: zone)
        let name = setting.timeZoneIdentifier
        guard let period = try? FinancialCalendar.cycle(containing: model.currentDate, startDay: setting.cycleStartDay, timeZone: name),
              let tz = TimeZone(identifier: name), let stats = try? finance.statistics(in: period, timeZone: name) else { return nil }
        let deposits = ownerId.map { user in
            let matches = finance.reserves.values.filter { entry in
                guard entry.deletedAt == nil, entry.depositedBy == user,
                      let instant = try? FinancialCalendar.instant(entry.depositDate, timeZone: name) else { return false }
                return instant >= period.start && instant < period.end
            }
            return (try? FinanceMoney.sum(matches.map { $0.amount.finalCNYMinor })) ?? 0
        } ?? stats.deposited
        return ["title": ownerId.map(model.name) ?? Copy.text("finance.cycle.current"),
                "period": Copy.format("finance.format.period", CivilDate(period.start, timeZone: tz).iso, CivilDate(period.end.addingTimeInterval(-1), timeZone: tz).iso),
                "summary": Copy.format("finance.cycle.summary", FinanceMoney.display(deposits), FinanceMoney.display(ownerId.map { stats.personal[$0] ?? 0 } ?? stats.totalExpenses))]
    }

    private var filters: [Filter] {
        func filter(_ action: String, _ label: String, _ current: String, _ values: [String], _ prefix: String) -> Filter {
            let options = (["all"] + values.filter { $0 != "all" }).map { key in
                let label = key == "all" ? Copy.text("finance.filter.all") : prefix.isEmpty ? (key.isEmpty ? Copy.text("finance.category.none") : key) : Copy.text(prefix + key)
                return ["value": key, "label": label]
            }
            return Filter(action: action, label: Copy.text(label), value: current, options: options)
        }
        return [
            filter("payment", "finance.payment.title", model.financialPaymentFilter, RelativeFinancePayment.allCases.map(\.rawValue), "finance.payment."),
            filter("source", "finance.filter.source", model.financialSourceFilter, ["standalone","date","bill"], "finance.source."),
            filter("status", "finance.filter.status", model.financialStatusFilter, ExpenseReviewStatus.allCases.map(\.rawValue), "finance.status."),
            filter("period", "finance.filter.period", model.financialDateFilter, ["shared","personal","partner","range"].filter { model.engine.context.peer != nil || $0 != "partner" }, "finance.period."),
            filter("category", "finance.field.category", model.financialCategoryFilter, Set(finance.expenses.values.map(\.category)).sorted(), "")
        ]
    }

    private func reminder(_ notice: FinanceReminder) -> Fields {
        var details = [notice.title]
        if let amount = notice.amount {
            if amount.currencyCode != "CNY" { details.append(FinanceMoney.display(amount.originalMinor, currency: amount.currencyCode)) }
            details.append(FinanceMoney.display(amount.finalCNYMinor))
            if let rate = amount.exchangeRate { details.append(Copy.format("finance.reminder.rate", rate.cnyPerOriginalUnit, rate.source, rate.quotedOn.iso)) }
        }
        if let payment = notice.payment { details.append(model.financialPaymentName(payment)) }
        return ["id": notice.id, "title": title(notice), "detail": details.joined(separator: " · "), "kind": notice.kind.rawValue]
    }

    func handle(_ command: TogetherWebView.Command) {
        guard model.sheet == nil, let action = command["action"], let value = command["value"] else { return }
        if action == "tab" { if let tab = FinanceTab(rawValue: value) { model.financeTab = tab }; return }
        switch action {
        case "create" where value == model.financeTab.rawValue:
            switch model.financeTab {
            case .reserves: model.showFinance(.deposit(nil, false))
            case .expenses: model.showFinance(.expense(nil))
            case .bills: model.showFinance(.bill(nil))
            }
            return
        case "settings": model.showFinance(.settings); return
        case "changes": model.showFinance(.changes); return
        default: break
        }
        if let notice = reminders.first(where: { $0.id == value }) {
            switch action {
            case "dismiss": model.dismissFinancialReminder(value); return
            case "reconcile", "skip", "modify":
                guard notice.kind == .reconcile, let id = notice.expenseId else { return }
                if action == "modify" { model.showFinance(.expense(id)) }
                else { model.perform { try model.engine.reviewExpense(id, status: action == "skip" ? .skipped : .reconciled) } }
                return
            case "occurrence":
                if let id = notice.billId, let month = notice.month { model.showFinance(.occurrence(id, month)) }
                return
            case "planned" where notice.kind == .plannedDeposit: model.showFinance(.deposit(nil, false)); return
            default: break
            }
        }
        if model.financeTab == .expenses {
            if let filter = filters.first(where: { $0.action == action }) {
                guard filter.options.contains(where: { $0["value"] == value }) else { return }
                switch action {
                case "payment": model.financialPaymentFilter = value
                case "category": model.financialCategoryFilter = value
                case "source": model.financialSourceFilter = value
                case "status": model.financialStatusFilter = value
                case "period": model.financialDateFilter = value
                default: break
                }
                return
            }
            if action == "search" { model.financialExpenseSearch = value; return }
            if action == "start" || action == "end" {
                guard let date = CivilDate(iso: value), let instant = try? FinancialCalendar.instant(date, timeZone: zone) else { return }
                if action == "start" { model.financialRangeStart = instant } else { model.financialRangeEnd = instant }
                return
            }
            if action == "event", value.isEmpty { model.showFinance(.dateEvent(nil)); return }
        }
        if model.financeTab == .reserves {
            if action == "opening" { model.showFinance(.deposit(StableID.make("finance-reserves-opening"), true)); return }
            if action == "spending" { model.financialPaymentFilter = "reserves"; model.financeTab = .expenses; return }
        }
        guard let id = UUID(uuidString: value) else { return }
        switch action {
        case "event" where finance.dateEvents[id] != nil: model.showFinance(.dateEvent(id))
        case "expense" where finance.expenses[id] != nil: model.showFinance(.expense(id))
        case "deposit", "revoke":
            guard model.financeTab == .reserves, let entry = finance.reserves[id], entry.deletedAt == nil else { return }
            if action == "deposit" { model.showFinance(.deposit(id, entry.kind == .opening)) }
            else if entry.kind != .opening { model.perform { try model.engine.deleteFinance(id, type: .reserveEntry) } }
        case "bill", "pause", "resume", "terminate":
            guard model.financeTab == .bills, let bill = finance.bills[id] else { return }
            if action == "bill" { model.showFinance(.bill(id)); return }
            guard bill.deletedAt == nil else { return }
            if action == "terminate" { model.perform { try model.engine.deleteFinance(id, type: .recurringBill) } }
            else if finance.isActive(bill, at: model.currentDate) == (action == "pause") {
                model.perform { try model.engine.setBillActive(id, active: action == "resume") }
            }
        default: break
        }
    }

    private var entries: [ExpenseEntry] {
        let range = model.financialRange
        return finance.expenses.values.filter { entry in
            let payment = model.financialPaymentFilter
            let mine = model.engine.identity.descriptor.userId
            let paid = payment == "all" || payment == "reserves" && entry.payment.kind == .reserves || payment == "aa" && entry.payment.kind == .equalSplit || payment == "own" && entry.payment.kind == .personal && entry.payment.userIds.contains(mine) || payment == "partner" && entry.payment.kind == .personal && !entry.payment.userIds.contains(mine)
            let source = model.financialSourceFilter
            let sourced = source == "all" || source == "bill" && entry.recurringBillId != nil || source == "date" && entry.dateEventId != nil || source == "standalone" && entry.recurringBillId == nil && entry.dateEventId == nil
            let inDate = range.map { period in (try? FinancialCalendar.instant(entry.occurredOn, timeZone: entry.timeZoneIdentifier)).map { $0 >= period.start && $0 < period.end } ?? false } ?? true
            return paid && sourced && inDate && (model.financialCategoryFilter == "all" || entry.category == model.financialCategoryFilter) && (model.financialStatusFilter == "all" || entry.status.rawValue == model.financialStatusFilter) && (model.financialExpenseSearch.isEmpty || entry.title.localizedCaseInsensitiveContains(model.financialExpenseSearch) || entry.category.localizedCaseInsensitiveContains(model.financialExpenseSearch))
        }.sorted { $0.occurredOn == $1.occurredOn ? $0.id.uuidString < $1.id.uuidString : $0.occurredOn > $1.occurredOn }
    }
    private func nextOccurrence(_ bill: RecurringBill) -> RecurringBillOccurrence? {
        var month = FinanceMonth(model.currentDate, timeZone: bill.timeZoneIdentifier)
        for _ in 0..<24 {
            if let value = try? model.engine.snapshot.finance.occurrence(bill, month: month), value.isActive, let date = try? FinancialCalendar.instant(value.date, timeZone: bill.timeZoneIdentifier, minuteOfDay: bill.minuteOfDay), date >= model.currentDate { return value }
            month = month.next
        }
        return nil
    }
    private var reminders: [FinanceReminder] {
        let hidden = (try? model.engine.financialReviewState().dismissedReminderIds) ?? []
        return model.financialReminders.filter { !hidden.contains($0.id) }
    }
    private func title(_ reminder: FinanceReminder) -> String {
        if reminder.kind == .forecast { return Copy.text("finance.reminder.forecast") }
        if reminder.kind == .plannedDeposit { return Copy.text("finance.reminder.plannedDeposit") }
        let zone = reminder.expenseId.flatMap { model.engine.snapshot.finance.expenses[$0]?.timeZoneIdentifier }.flatMap(TimeZone.init(identifier:)) ?? .current
        let isNextDay = CivilDate(model.currentDate, timeZone: zone) == CivilDate(reminder.scheduledAt, timeZone: zone)
        return Copy.text(isNextDay ? "finance.reminder.review" : "finance.reminder.overdue")
    }
}
