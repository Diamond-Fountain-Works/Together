package com.together.android.ui

import android.content.Context
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import com.together.android.R
import com.together.android.data.TogetherRepository
import com.together.domain.*
import com.together.protocol.*
import java.time.*
import kotlinx.serialization.json.*
import org.json.JSONArray
import org.json.JSONObject

internal fun cnyDisplay(value: Long) = "¥" + Money.string(value)

internal fun visibleCards(s: TogetherRepository.State) =
    (s.privateCards +
            s.snapshot
                .of("paymentMethod")
                .filter { it.deletedAt == null && it.fields.bool("shared") == true }
                .map { it.fields.data("card").jsonObject })
        .distinctBy { it.getValue("id").jsonPrimitive.content }

private val tabs = mapOf("reserves" to "reserveEntry", "expenses" to "expense", "bills" to "recurringBill")

@Composable
internal fun financesPage(
    state: TogetherRepository.State, tab: String, onTab: (String) -> Unit,
    edit: (String, ProjectedEntity?) -> Unit, settings: () -> Unit, dismiss: (String) -> Unit,
): WorkspacePage {
    val context = LocalContext.current
    var period by rememberSaveable { mutableStateOf("all") }
    var funding by rememberSaveable { mutableStateOf("all") }
    var status by rememberSaveable { mutableStateOf("all") }
    var source by rememberSaveable { mutableStateOf("all") }
    var category by rememberSaveable { mutableStateOf("") }
    val ledger = LedgerPage(context, state, tab)
    if (tab != "bills") {
        ledger.filter("period", R.string.label_period, period, { period = it },
            "shared" to R.string.label_shared_cycle, "me" to R.string.label_my_cycle)
        ledger.totals(period)
    }
    if (tab == "expenses") {
        ledger.filter("funding", R.string.label_payment, funding, { funding = it },
            "reserves" to R.string.label_shared_reserves, "me" to R.string.payment_me,
            "partner" to R.string.payment_partner, "equalSplit" to R.string.payment_aa)
        ledger.filter("status", R.string.label_status, status, { status = it },
            "provisional" to R.string.status_provisional, "reconciled" to R.string.status_reconciled,
            "skipped" to R.string.status_skipped)
        ledger.filter("source", R.string.label_source, source, { source = it },
            "standalone" to R.string.label_standalone, "date" to R.string.label_date_event, "bill" to R.string.tab_bills)
        ledger.expenses(funding, status, source, category)
    }
    return WorkspacePage(ledger.page) { command ->
        val action = command.optString("action")
        val value = command.optString("value")
        when (action) {
            "tab" -> if (value in tabs) onTab(value)
            "settings" -> settings()
            "search" -> if (tab == "expenses") category = value
            "spending" -> { funding = "reserves"; status = "all"; source = "all"; category = ""; onTab("expenses") }
            "create" -> if (state.canWrite && value == tab) edit(tabs.getValue(tab), null)
            "opening" -> if (tab == "reserves" && state.canWrite)
                edit("opening", state.snapshot.entities[stableId("finance-reserves-opening")])
            "dismiss" -> if (value in ledger.notices) dismiss(value)
            "review" -> ledger.notices[value]?.let { r ->
                when (r.kind) {
                    "depositPlan" -> if (state.canWrite) edit("reserveEntry", null)
                    else -> state.snapshot.entities[r.entityId]?.let { edit(if (r.kind == "before") "forecast" else "expense", it) }
                }
            }
            "event" -> if (tab == "expenses" && value.isEmpty() && state.canWrite) edit("dateEvent", null)
                else ledger.open(value, "dateEvent", edit)
            "open" -> ledger.open(value, null, edit)
            else -> ledger.select[action]?.invoke(value)
        }
    }
}

private class LedgerPage(private val context: Context, state: TogetherRepository.State, private val tab: String) {
    private val snapshot = state.snapshot
    private val now = state.now
    private val me = requireNotNull(state.descriptor).userId
    private val zone = state.authorization?.archive?.genesis?.body?.sharedTimeZoneIdentifier ?: ZoneId.systemDefault().id
    private val names = members(state).associateWith {
        snapshot.entities[it]?.fields?.text("displayName") ?: text(if (it == me) R.string.label_you else R.string.label_partner)
    }
    private val entries = mutableMapOf<String, ProjectedEntity>()
    private val filters = JSONArray()
    private val stats = JSONArray()
    private val rows = JSONArray()
    private val spending = JSONArray()
    private val events = JSONArray()
    private val categories = JSONArray()
    private var inPeriod: (ProjectedEntity) -> Boolean = { true }
    val select = mutableMapOf<String, (String) -> Unit>()
    val notices = BusinessQueries.reminders(snapshot, now, me).filterNot { it.id in state.dismissedReminders }.associateBy { it.id }
    val page = JSONObject().put("kind", "finance").put("tab", tab).put("create", state.canWrite)
        .put("readOnly", !state.canWrite).put("filters", filters).put("rows", rows).put("spending", spending)
        .put("statistics", stats).put("categories", categories).put("cycles", JSONArray()).put("events", events)
        .put("reminders", JSONArray(notices.values.map(::reminder))).put("reviewLabel", text(R.string.action_review_bill))
        .put("dismissLabel", text(R.string.action_dismiss)).put("empty", text(when (tab) {
            "expenses" -> R.string.empty_expenses
            "bills" -> R.string.empty_bills
            else -> R.string.empty_deposits
        }))

    init {
        if (tab == "bills") for (bill in records("recurringBill").sortedBy { it.fields.text("title") }) {
            val month = FinanceMonth.at(now, bill.fields.text("zone")!!).next
            val next = FinanceProjection.occurrence(bill, month, snapshot)
            val day = context.getString(R.string.bill_day, bill.fields.number("day") ?: 1)
            rows.put(row(bill, "$day · ${month.iso}", next.amount, text(if (next.active) R.string.status_active else R.string.status_paused)))
        }
    }

    private fun text(id: Int) = context.getString(id)
    private fun records(type: String) = snapshot.of(type).filter { it.deletedAt == null && inPeriod(it) }
    fun open(id: String, type: String?, edit: (String, ProjectedEntity?) -> Unit) {
        val entry = entries[id] ?: return
        if ((type == "dateEvent") == (entry.base.entityType == "dateEvent")) edit(entry.base.entityType, entry)
    }

    fun filter(action: String, label: Int, value: String, change: (String) -> Unit, vararg options: Pair<String,Int>) {
        val choices = listOf("all" to R.string.filter_all) + options
        select[action] = { id -> if (choices.any { it.first == id }) change(id) }
        filters.put(JSONObject().put("action", action).put("label", text(label)).put("value", value)
            .put("options", JSONArray(choices.map { JSONObject().put("value", it.first).put("label", text(it.second)) })))
    }

    fun totals(period: String) {
        if (period != "all") {
            val setting = snapshot.entities[stableId("finance-settings:${if (period == "me") me else "shared"}")]
            val z = setting?.fields?.text("zone") ?: zone
            val (start, end) = FinancialCalendar.cycle(now, (setting?.fields?.number("day") ?: 1).toInt(), z)
            inPeriod = { e ->
                val at = FinancialCalendar.instant(e.ledger.date, e.fields.text("zone") ?: z)
                at >= start && at < end
            }
            val tz = ZoneId.of(z)
            page.put("period", "${start.atZone(tz).toLocalDate()} – ${end.atZone(tz).toLocalDate()}")
        }
        val s = FinanceProjection.statistics(snapshot, inPeriod)
        fun total(name: String, amount: Long) { stats.put(JSONObject().put("label", name).put("amount", cnyDisplay(amount))) }
        if (tab == "reserves") {
            total(text(R.string.label_book_balance), s.bookBalance)
            total(text(R.string.label_verified_balance), s.verifiedBalance)
            total(text(R.string.label_provisional_amount), s.provisional)
            records("reserveEntry").sortedByDescending { it.ledger.date }.forEach { rows.put(entry(it)) }
            records("expense").filter { it.fields.text("status") != "skipped" && it.ledger.payment.kind == "reserves" }
                .forEach { spending.put(entry(it)) }
        } else {
            total(text(R.string.label_total_expenses), s.total)
            for ((id,name) in names) total(name, s.personal[id] ?: 0)
            total(text(R.string.label_shared_reserves), s.shared)
        }
    }

    fun expenses(funding: String, status: String, source: String, category: String) {
        page.put("search", category).put("searchLabel", text(R.string.label_category_filter))
        for (e in snapshot.of("dateEvent").filter { it.deletedAt == null }.sortedByDescending { it.ledger.date }) {
            entries[e.id] = e
            events.put(JSONObject().put("id", e.id).put("title", e.fields.text("title") + " · " + e.ledger.date.iso))
        }
        val filtered = records("expense").filter { e ->
            val f = e.fields
            val p = e.ledger.payment
            (funding == "all" || when (funding) {
                "me" -> p.kind == "personal" && me in p.userIds
                "partner" -> p.kind == "personal" && me !in p.userIds
                else -> p.kind == funding
            }) && (status == "all" || f.text("status") == status) &&
                (category.isBlank() || f.text("category") == category) && when (source) {
                    "bill" -> f.id("billId") != null
                    "date" -> f.id("eventId") != null
                    "standalone" -> f.id("billId") == null && f.id("eventId") == null
                    else -> true
                }
        }
        filtered.sortedByDescending { it.ledger.date }.forEach { rows.put(entry(it)) }
        val groups = filtered.filter { it.fields.text("status") != "skipped" }.groupBy { it.fields.text("category").orEmpty() }
        for ((label,items) in groups.toSortedMap()) categories.put(label.ifBlank { text(R.string.label_uncategorized) } +
            " · " + cnyDisplay(Money.sum(items.map { it.ledger.amount.finalCNYMinor })))
    }

    private fun entry(e: ProjectedEntity) = row(e, e.ledger.date.iso, e.ledger.amount, when (e.fields.text("status")) {
        "provisional" -> text(R.string.status_provisional)
        "skipped" -> text(R.string.status_skipped)
        null -> ""
        else -> text(R.string.status_reconciled)
    })

    private fun row(e: ProjectedEntity, detail: String, amount: Amount, status: String): JSONObject {
        entries[e.id] = e
        val original = if (amount.currencyCode == "CNY") "" else " · " + Money.string(amount.originalMinor, amount.currencyCode) + " " + amount.currencyCode
        return JSONObject().put("id", e.id).put("title", e.fields.text("title") ?: names[e.fields.id("depositedBy")] ?: text(R.string.label_partner))
            .put("amount", cnyDisplay(amount.finalCNYMinor)).put("detail", detail + original)
            .put("status", status).put("menu", JSONArray()).put("action", "open")
    }

    private fun reminder(r: BusinessQueries.Reminder): JSONObject {
        val entity = snapshot.entities.getValue(r.entityId)
        val detail = mutableListOf<String>()
        entity.fields.text("title")?.let(detail::add)
        if (r.kind == "before") {
            val tomorrow = now.atZone(ZoneId.of(entity.fields.text("zone")!!)).toLocalDate().plusDays(1)
            val amount = FinanceProjection.occurrence(entity, FinanceMonth(tomorrow.year, tomorrow.monthValue), snapshot).amount
            detail.add(Money.string(amount.originalMinor, amount.currencyCode) + " " + amount.currencyCode + " → " + cnyDisplay(amount.finalCNYMinor))
            amount.exchangeRate?.let { detail.add(it.getValue("cnyPerOriginalUnit").jsonPrimitive.content + " · " + it.getValue("source").jsonPrimitive.content) }
        }
        return JSONObject().put("id", r.id).put("kind", "review").put("detail", detail.joinToString(" · "))
            .put("title", text(when (r.kind) {
                "before" -> R.string.reminder_before_bill
                "depositPlan" -> R.string.reminder_planned_deposit
                else -> R.string.reminder_review_bill
            }))
    }
}
