package com.together.android.ui

import android.content.Context
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalContext
import com.together.android.R
import com.together.android.data.TogetherRepository
import com.together.domain.*
import com.together.protocol.*
import java.time.*
import kotlinx.coroutines.*
import kotlinx.serialization.json.*
import org.json.JSONArray
import org.json.JSONObject

@Composable
internal fun FinanceForm(kind: String, entry: ProjectedEntity?, state: TogetherRepository.State,
                        repository: TogetherRepository, missing: Boolean = false, onClose: () -> Unit) {
    if (missing || (kind=="forecast" && entry==null) || state.descriptor==null) {
        FormSheet(R.string.error_record_changed, onClose) {}
        return
    }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val editor = remember(kind, entry?.id, state.descriptor?.userId) {
        FinanceEditor(context, repository, state, entry, kind, onClose)
    }
    WebSheet(editor.page, "finance.editor", editor::cancel) { raw -> scope.launch { editor.receive(raw) } }
}

private fun option(value: String, label: String) = JSONObject().put("value", value).put("label", label)
private fun JsonObject.field(key: String) = get(key)?.jsonPrimitive?.contentOrNull.orEmpty()

/** One editor owns the initial baseline. The repository validates the write against its live snapshot. */
private class FinanceEditor(
    private val context: Context,
    private val repository: TogetherRepository,
    private val initial: TogetherRepository.State,
    private val entry: ProjectedEntity?,
    kind: String,
    private val close: () -> Unit,
) {
    private val me = initial.descriptor!!.userId
    private val users = members(initial)
    private val zone = entry?.fields?.text("zone")
        ?: initial.authorization?.archive?.genesis?.body?.sharedTimeZoneIdentifier ?: ZoneId.systemDefault().id
    private val cards get() = visibleCards(repository.state.value)
    private val currency by lazy { currencies(context) }
    private val memberOptions by lazy { JSONArray(users.map { option(it, name(it)) }) }
    private var parent: JSONObject? = null
    private var card: JsonObject? = null
    private var baseline: FinanceProjection.Occurrence? = null
    private var busy = false
    private var closed = false
    private val type get() = page.getString("type")
    var page by mutableStateOf(JSONObject())
        private set

    init {
        when (kind) {
            "settings" -> settings()
            "forecast" -> ledger("occurrence", nextDue())
            "recurringBill" -> ledger("bill", if (entry == null) null else FinanceMonth.at(initial.now, zone).next)
            "dateEvent" -> ledger("event")
            "reserveEntry" -> ledger("deposit")
            "opening" -> ledger("opening")
            "expense" -> ledger("expense")
            else -> page = screen("history", R.string.error_record_changed, JSONObject(), JSONObject())
        }
    }

    private fun text(id: Int) = context.getString(id)
    private fun name(id: String) = initial.snapshot.entities[id]?.fields?.text("displayName")
        ?: text(if (id == me) R.string.label_you else R.string.label_partner)
    private fun screen(type: String, title: Int, values: JSONObject, options: JSONObject, editing: Boolean = false) =
        JSONObject().put("kind", "financeEditor").put("type", type).put("token", uid()).put("title", text(title))
            .put("values", values).put("options", options).put("editing", editing)
            .put("details", JSONArray()).put("rows", JSONArray()).put("preview", JSONArray())
            .put("readOnly", !initial.canWrite).put("allowOpeningNotes", true)
            .put("manageBill", type == "bill").put("canRemoveEntry", type in setOf("bill", "opening", "deposit"))
            .put("skipProvisionalOnly", true).put("supportsNotifications", false)

    private fun nextDue(): FinanceMonth {
        val bill = requireNotNull(entry)
        val current = FinanceMonth.at(initial.now, zone)
        val due = FinanceProjection.occurrence(bill, current, initial.snapshot)
        val instant = FinancialCalendar.instant(due.day, zone, bill.fields.number("minute")?.toInt())
        return maxOf(if (instant > initial.now) current else current.next, FinanceMonth.from(bill.fields.data("startMonth")))
    }

    private fun ledger(type: String, month: FinanceMonth? = null) {
        val title = when (type) {
            "occurrence" -> R.string.action_override_occurrence
            "event" -> R.string.label_date_event
            "deposit" -> R.string.action_deposit
            "opening" -> R.string.action_opening_balance
            "bill" -> R.string.action_recurring_bill
            else -> R.string.action_expense
        }
        val f = entry?.fields
        val values = JSONObject().put("title", f?.text("title").orEmpty()).put("notes", f?.text("notes").orEmpty())
            .put("category", f?.text("category").orEmpty())
        val options = JSONObject()
        val data = screen(type, title, values, options, entry != null)
        if (type != "bill" && type != "occurrence") {
            values.put("date", f?.optionalData("date")?.let(CivilDate::from)?.iso ?: dayKey(initial.now, zone))
                .put("fixedDate", (f?.id("billId") != null).toString())
        }
        if (type == "event") { page = data; return }
        val occurrence = if (entry != null && month != null)
            FinanceProjection.occurrence(entry, month, initial.snapshot) else null
        if (type == "bill") baseline = occurrence
        val amount = occurrence?.amount ?: f?.optionalData("amount")?.let(Amount::from)
        val rate = amount?.exchangeRate
        options.put("currency", currency)
        values.put("original", amount?.let { Money.string(it.originalMinor, it.currencyCode) }.orEmpty())
            .put("currency", amount?.currencyCode ?: "CNY")
            .put("actualCNY", amount?.takeIf { it.settlementBasis == "actualCNY" }?.let { Money.string(it.finalCNYMinor) }.orEmpty())
            .put("rate", rate?.field("cnyPerOriginalUnit").orEmpty()).put("source", rate?.field("source").orEmpty())
            .put("quoted", rate?.get("quotedOn")?.let(CivilDate::from)?.iso ?: dayKey(initial.now,"Etc/UTC"))
        if (type == "deposit" || type == "opening") {
            options.put("member", memberOptions)
            values.put("member", f?.id("depositedBy") ?: me)
        } else {
            val method = occurrence?.payment ?: f?.optionalData("payment")?.let(Payment::from)
            val payments = JSONArray().put(option("reserves", text(R.string.label_shared_reserves))).put(option("own", text(R.string.payment_me)))
            if (users.size == 2) payments.put(option("partner", text(R.string.payment_partner))).put(option("aa", text(R.string.payment_aa)))
            options.put("payment", payments)
            values.put("payment", when (method?.kind) {
                "personal" -> if (me in method.userIds) "own" else "partner"
                "equalSplit" -> "aa"
                else -> "reserves"
            }).put("cardId", method?.paymentMethodId.orEmpty())
            val methods = cards
            if (methods.isNotEmpty()) {
                val choices = JSONArray().put(option("",text(R.string.label_none)))
                methods.forEach { choices.put(option(it.field("id"), it.field("name")+" · "+it.field("lastFour"))) }
                options.put("cardId",choices)
            }
        }
        if (type == "expense") {
            values.put("event", f?.id("eventId").orEmpty()).put("status",f?.text("status").orEmpty())
            val events = JSONArray().put(option("", text(R.string.label_none)))
            initial.snapshot.of("dateEvent").filter { it.deletedAt == null || it.id == f?.id("eventId") }
                .forEach { events.put(option(it.id, it.fields.text("title").orEmpty())) }
            options.put("event",events)
        }
        if (type == "bill") {
            val now = initial.now.atZone(ZoneId.of(zone))
            values.put("zone", zone).put("day", (f?.number("day") ?: 1L).toString())
                .put("time", now.toLocalTime().withSecond(0).withNano(0).toString()).put("start", now.toLocalDate().toString())
            if (entry != null) {
                data.put("active",occurrence?.active == true)
                data.getJSONArray("details").put(text(R.string.guidance_next_month)).put(context.getString(R.string.bill_day, values.getInt("day")))
            }
        }
        if (type == "occurrence") {
            data.put("monthLabel",text(R.string.label_occurrence_month))
            values.put("month",month!!.iso)
            data.getJSONArray("details").put(values.getString("title"))
        }
        page = data
    }

    private fun settings() {
        val values = JSONObject().put("scope","shared")
        for (scope in listOf("shared","personal")) {
            val fields = setting(scope)?.fields
            values.put(scope+"Day", (fields?.number("day") ?: 1L).toString()).put(scope+"Zone", fields?.text("zone") ?: zone)
            if (scope == "personal") {
                for ((key,field) in mapOf("salary" to "salaryDay","plan" to "depositDay")) {
                    val day = fields?.number(field)
                    values.put(key+"Enabled",(day != null).toString()).put(key+"Day",(day ?: 1L).toString())
                }
            }
        }
        page = screen("settings", R.string.action_finance_settings, values, JSONObject()).put("rows",cardRows())
    }
    private fun setting(scope: String) = initial.snapshot.entities[stableId("finance-settings:" + if (scope=="shared") "shared" else me)]
    private fun cardRows() = JSONArray(cards.map {
        JSONObject().put("id",it.field("id")).put("editable",(it.field("ownerId")==me).toString())
            .put("title",it.field("name")+" · "+it.field("lastFour"))
            .put("detail",it.field("bankName")+" · "+name(it.field("holderId")))
    })
    private fun openCard(id: String, form: JSONObject) {
        card = if (id.isBlank()) null else cards.single { it.field("id")==id && it.field("ownerId")==me }
        val values = JSONObject().put("name",card?.field("name").orEmpty()).put("bank",card?.field("bankName").orEmpty())
            .put("lastFour",card?.field("lastFour").orEmpty()).put("shared",card?.field("isShared") ?: "false")
            .put("holder",card?.field("holderId") ?: me).put("kind",card?.field("cardKind") ?: "debit")
            .put("hasCurrency",(!card?.field("currencyCode").isNullOrEmpty()).toString())
            .put("currency",card?.field("currencyCode")?.ifBlank { "CNY" } ?: "CNY")
        val options = JSONObject().put("holder",memberOptions).put("currency",currency)
            .put("kind",JSONArray().put(option("debit",text(R.string.label_debit))).put(option("credit",text(R.string.label_credit))))
        rememberParent(form)
        page = screen("card",R.string.label_payment_methods,values,options,card!=null)
    }
    private fun rememberParent(form: JSONObject) {
        val draft = page.getJSONObject("values")
        draft.keys().asSequence().toList().forEach { if (form.has(it)) draft.put(it,form.getString(it)) }
        parent = page
    }
    private fun finish() {
        val previous = parent
        if (previous == null) {
            closed = true
            close()
        } else {
            parent = null
            card = null
            if (previous.getString("type") == "settings") previous.put("rows",cardRows())
            page = previous.put("token",uid()).put("busy",false).put("error","")
        }
    }
    fun cancel() { if(!busy && !closed) finish() }

    private fun payment(form: JSONObject): Payment {
        val id = form.optString("cardId").ifEmpty { null }
        return when(form.getString("payment")) {
            "reserves" -> Payment("reserves",emptyList(),id)
            "own" -> Payment("personal",listOf(me),id)
            "partner" -> Payment("personal",listOf(users.single { it!=me }),id)
            "aa" -> Payment("equalSplit",users.sorted(),id)
            else -> throw ProtocolException("INVALID_PAYMENT")
        }.also { it.validate(users.toSet()) }
    }
    private fun preview(form: JSONObject) {
        val lines = JSONArray()
        runCatching {
            val value = amount(form).finalCNYMinor
            lines.put(cnyDisplay(value))
            if (form.optString("payment")=="aa") payment(form).allocations(value).forEach { (user,share) ->
                lines.put(name(user)+" · "+cnyDisplay(share))
            }
        }
        page = JSONObject(page.toString()).put("preview",lines).put("revision",form.optString("revision"))
    }
    suspend fun receive(raw: String) {
        val form = runCatching { JSONObject(raw) }.getOrNull() ?: return
        if (busy || closed || form.optString("token")!=page.optString("token")) return
        val action = form.optString("action")
        val id = form.optString("value")
        if (action=="cancel") { cancel(); return }
        if (action=="preview") {
            if (page.getJSONObject("options").has("currency") && type!="card") preview(form)
            return
        }
        try {
            requireProtocol(repository.state.value.descriptor?.userId==me && repository.state.value.canWrite,"NOT_READY")
            if (action=="card" && type=="settings") { openCard(id,form); return }
            if (action=="forecast" && type=="bill" && entry!=null) { rememberParent(form); ledger("occurrence",nextDue()); return }
            if (action=="month" && type=="occurrence") { ledger(type,FinanceMonth.parse(id)); return }
            busy = true
            page = JSONObject(page.toString()).put("busy",true)
            when {
                action=="removeCard" && type=="settings" -> {
                    repository.deleteCard(id)
                    page = JSONObject(page.toString()).put("rows",cardRows()).put("busy",false)
                    return
                }
                type=="card" && action=="save" -> {
                    requireProtocol(card==null || card in cards, "RECORD_CHANGED")
                    repository.saveCard(buildJsonObject {
                        put("id",card?.field("id") ?: uid()); put("ownerId",me); put("holderId",form.getString("holder"))
                        put("name",form.getString("name")); put("bankName",form.getString("bank"))
                        put("lastFour",form.getString("lastFour")); put("cardKind",form.getString("kind"))
                        if (form.optBoolean("hasCurrency")) put("currencyCode",form.getString("currency"))
                        put("isShared",form.getBoolean("shared"))
                    })
                }
                else -> {
                    val current = type
                    val original = page.getJSONObject("values")
                    repository.execute { mutations(current,action,form,original) }
                }
            }
            finish()
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            val code = (e as? ProtocolException)?.code ?: "LOCAL_OPERATION_FAILED"
            page = JSONObject(page.toString()).put("busy",false).put("error",text(errorCopy(code)))
        } finally { busy = false }
    }

    private fun BusinessCommands.mutations(screen: String, action: String, form: JSONObject, original: JSONObject): List<PlannedMutation> {
        val item = entry
        requireProtocol(actor == me, "NOT_READY")
        if (item != null) requireProtocol(snapshot.entities[item.id]?.deletedAt == null && item.id in snapshot.entities,"MISSING_RECORD")
        if (action=="delete" && item!=null && screen!="occurrence") {
            requireProtocol(snapshot.entities[item.id]==item,"RECORD_CHANGED")
            return listOf(delete(item.id))
        }
        if (screen=="expense" && item!=null && action in listOf("reconcile","skip")) {
            requireProtocol(item.fields.text("status")=="provisional","RECORD_CHANGED")
            if(action=="reconcile") requireProtocol(amount(form)==Amount.from(item.fields.data("amount")) &&
                payment(form)==Payment.from(item.fields.data("payment")), "RECORD_CHANGED")
            return listOf(reviewExpense(item.id,action=="skip",item))
        }
        if (screen=="bill" && item!=null && action in listOf("pause","resume")) return listOf(billActive(item.id,action=="resume"))
        requireProtocol(action=="save","INVALID_RECORD")
        val title = form.optString("title")
        val notes = form.optString("notes")
        val category = form.optString("category")
        fun date() = CivilDate.parse(form.getString("date"))
        return when(screen) {
            "settings" -> listOf("shared","personal").mapNotNull { scope ->
                val key = scope+"Day"
                val personal = scope=="personal"
                val keys = listOf(key,scope+"Zone") + if(personal) listOf("salaryDay","planDay","salaryEnabled","planEnabled") else emptyList()
                if(keys.all { form.optString(it)==initialSettings.getString(it) }) null else
                    cycle(if(personal) me else null,form.getInt(key),form.getString(scope+"Zone"),
                        if(personal && form.optBoolean("salaryEnabled")) form.getInt("salaryDay") else null,
                        if(personal && form.optBoolean("planEnabled")) form.getInt("planDay") else null,setting(scope))
            }
            "event" -> listOf(dateEvent(item?.id,title,date(),notes))
            "opening","deposit" -> listOf(deposit(item?.id,amount(form),form.getString("member"),date(),notes,screen=="opening",item))
            "occurrence" -> listOf(forecast(item!!.id,FinanceMonth.parse(original.getString("month")),amount(form),payment(form)))
            "bill" -> if (item==null) {
                val start=if(form.optBoolean("customStart")) FinanceMonth.parse(form.getString("start").take(7)) else null
                val time=if(form.optBoolean("specificTime")) LocalTime.parse(form.getString("time")).toSecondOfDay()/60 else null
                listOf(bill(title,amount(form),payment(form),form.getInt("day"),form.getString("zone"),category,start,time))
            } else billDefaults(item.id,title,category,amount(form),payment(form),item,baseline)
            "expense" -> {
                if(item?.fields?.id("billId")!=null) requireProtocol(form.getString("date")==original.getString("date"),"INVALID_DATE")
                listOf(expense(item?.id,title,amount(form),payment(form),date(),category,notes,form.optString("event").ifBlank { null },item))
            }
            else -> throw ProtocolException("INVALID_RECORD")
        }
    }
    private val initialSettings = JSONObject(page.getJSONObject("values").toString())
}

private fun amount(form: JSONObject): Amount {
    val rate = form.optString("rate")
    val currency = form.getString("currency")
    val quote = if(rate.isBlank() || currency=="CNY") null else buildJsonObject {
        put("cnyPerOriginalUnit",rate)
        put("source",form.optString("source"))
        put("quotedOn",CivilDate.parse(form.getString("quoted")).json())
    }
    return Amount.create(form.getString("original"),currency,form.optString("actualCNY").ifBlank { null },quote)
}

private fun currencies(context: Context): JSONArray {
    val locale = context.resources.configuration.locales[0]
    val names =
        mapOf(
            "CNY" to R.string.currency_cny,
            "USD" to R.string.currency_usd,
            "EUR" to R.string.currency_eur,
            "JPY" to R.string.currency_jpy,
            "GBP" to R.string.currency_gbp,
            "HKD" to R.string.currency_hkd,
            "KRW" to R.string.currency_krw,
            "SGD" to R.string.currency_sgd,
        )
    val labels =
        Money.currencies.mapValues { (code, info) ->
            info.getValue("symbol").jsonPrimitive.content +
                " " +
                code +
                " — " +
                (names[code]?.let { context.getString(it) }
                    ?: runCatching {
                        val name = java.util.Currency.getInstance(code)
                            .getDisplayName(locale)
                        if (locale.language == "zh" &&
                            name.none { it in '\u4e00'..'\u9fff' }) code else name
                    }.getOrElse {
                        if (locale.language == "zh") code
                        else info.getValue("name").jsonPrimitive.content
                    })
        }
    return JSONArray((names.keys + labels.keys.sorted()).map { option(it,labels[it] ?: it) })
}
