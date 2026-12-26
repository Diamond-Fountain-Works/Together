package com.together.android.ui

import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.res.stringResource
import com.together.android.R
import com.together.android.data.TogetherRepository
import com.together.domain.*
import com.together.protocol.*
import org.json.JSONArray
import org.json.JSONObject

@Composable
internal fun wishesPage(
    state: TogetherRepository.State,
    onCreate: () -> Unit,
    onGrant: (ProjectedEntity) -> Unit,
    onConnect: () -> Unit,
): WorkspacePage {
    val users = members(state)
    val grants =
        state.snapshot
            .of("wishGrant")
            .sortedWith(
                compareByDescending<ProjectedEntity> { it.fields.text("grantedOn") }
                    .thenByDescending { it.base }
            )
    val fulfilled = state.snapshot.wishes.values.filter { it.status == "fulfilled" }
    val counts = fulfilled.groupingBy { it.grantId }.eachCount()
    val directions = JSONArray()
    if (users.size == 2) for (left in users) {
        val right = users.single { it != left }
        val total = grants.filter { it.fields.id("fulfillerId") == left }.sumOf { state.snapshot.grantTotals[it.id] ?: 0L }
        val completed = fulfilled.count { it.fulfiller == left }
        directions.put(JSONObject().put("title", memberName(state, left) + " → " + memberName(state, right))
            .put("total", total.toString()).put("fulfilled", completed.toString()).put("remaining", (total - completed).toString()))
    }
    val rows = JSONArray()
    for (g in grants) {
        val total = state.snapshot.grantTotals[g.id] ?: 0L
        val completed = counts[g.id] ?: 0
        val names = memberName(state, g.fields.id("fulfillerId")!!) + " → " + memberName(state, g.fields.id("beneficiaryId")!!)
        rows.put(JSONObject().put("id", g.id).put("date", g.fields.text("grantedOn").orEmpty())
            .put("title", stringResource(R.string.grant_added, g.fields.number("quantity") ?: 0))
            .put("names", names).put("notes", g.fields.text("notes").orEmpty())
            .put("balance", stringResource(R.string.wish_totals, total, completed, total - completed)))
    }
    val page = JSONObject().put("kind", "wishes").put("paired", users.size >= 2)
        .put("create", state.canWrite && users.size == 2)
        .put("directions", directions).put("rows", rows).put("conflicts", JSONArray())
    return WorkspacePage(page) { command ->
        when (command.optString("action")) {
            "create" -> if (state.canWrite && users.size == 2) onCreate()
            "connect" -> onConnect()
            "grant" -> grants.firstOrNull { it.id == command.optString("value") }?.let(onGrant)
        }
    }
}

@Composable
internal fun GrantForm(
    state: TogetherRepository.State,
    repository: TogetherRepository,
    onClose: () -> Unit,
    onError: (String) -> Unit,
) {
    val users = members(state)
    val zone = state.authorization?.archive?.genesis?.body?.sharedTimeZoneIdentifier ?: "Etc/UTC"
    val values = JSONObject().put("assigned", state.descriptor?.userId.orEmpty()).put("quantity", "")
        .put("date", dayKey(state.now, zone)).put("notes", "")
    val page = planPage(state, "grant", values).put("quantityLimit", 10000)
        .put("readOnly", !state.canWrite || users.size != 2)
    PlanSheet(page, "wish.grant.editor", onClose, onError) { action, data ->
        if (action != "save") return@PlanSheet
        val giver = data.getString("assigned")
        repository.execute {
            listOf(grant(giver, users.single { it != giver }, data.getString("quantity").toLong(),
                CivilDate.parse(data.getString("date")), data.getString("notes")))
        }
    }
}

@Composable
internal fun GrantDetail(
    grantId: String, state: TogetherRepository.State, repository: TogetherRepository,
    onClose: () -> Unit, onError: (String) -> Unit,
) {
    val grant = state.snapshot.entities[grantId]
    val actor = state.descriptor?.userId
    if (grant == null || grant.deletedAt != null || actor == null) {
        FormSheet(R.string.error_record_changed, onClose) {}
        return
    }
    var mode by rememberSaveable(grantId) { mutableStateOf("detail") }
    var wishId by rememberSaveable(grantId) { mutableStateOf<String?>(null) }
    val canAdd = state.canWrite && grant.fields.id("beneficiaryId") == actor
    val canAdjust = state.canWrite && grant.base.actorId == actor
    val wishes = state.snapshot.wishes.values.filter { it.grantId == grantId }
    val available = (state.snapshot.grantTotals[grantId] ?: 0) > wishes.count { it.status != "conflict" }
    if (mode != "detail") {
        val baseline = remember(wishId) { wishes.find { it.id == wishId }?.copy() }
        val values = JSONObject().put("title", baseline?.title.orEmpty())
            .put("notes", baseline?.description.orEmpty()).put("quantity", "")
        val page = planPage(state, mode, values).put("quantityLimit", 10000)
        if (wishId != null) page.put("editorTitle", stringResource(R.string.action_edit))
            .put("saveLabel", stringResource(R.string.action_save))
        PlanSheet(page, "wish.$mode", { mode = "detail" }, onError) { action, data ->
            if (action != "save") return@PlanSheet
            val notes = data.getString("notes")
            repository.execute {
                if (mode == "adjust") listOf(adjustment(grantId, data.getString("quantity").toLong(), notes))
                else {
                    if (wishId != null) {
                        val current = snapshot.wishes[wishId]
                        requireProtocol(baseline != null && current?.grantId == grantId &&
                            current.status in setOf("open", "completionRequested"), "MISSING_RECORD")
                    }
                    listOf(wish(grantId, data.getString("title"), notes, wishId, baseline))
                }
            }
        }
        return
    }
    val rows = JSONArray()
    val edits = mutableSetOf<String>()
    val commands = mutableMapOf<Pair<String, String>, String>()
    for (w in wishes) {
        val edit = canAdd && w.status in setOf("open", "completionRequested")
        if (edit) edits.add(w.id)
        val action = when {
            state.canWrite && w.fulfiller == actor && w.status == "open" -> {
                commands["request" to w.id] = "requestFulfillment"
                "request"
            }
            edit && w.status == "completionRequested" -> {
                commands["confirm" to w.id] = "confirmFulfillment"
                commands["reject" to w.id] = "rejectFulfillment"
                "review"
            }
            else -> ""
        }
        val status = when (w.status) {
            "fulfilled" -> R.string.status_wish_fulfilled
            "completionRequested" -> R.string.status_wish_requested
            "conflict" -> R.string.status_conflict
            else -> R.string.status_wish_open
        }
        rows.put(JSONObject().put("title", w.title).put("notes", w.description).put("id", w.id)
            .put("status", stringResource(status)).put("action", action).put("edit", edit))
    }
    val adjustments = JSONArray()
    for (a in state.snapshot.of("grantAdjustment").filter { it.fields.id("grantId") == grantId }) {
        val suffix = if (a.fields.bool("effective") == true) "" else " · " + stringResource(R.string.status_conflict)
        adjustments.put((a.fields.number("delta") ?: 0).toString() + " · " + a.fields.text("notes").orEmpty() + suffix)
    }
    val page = JSONObject().put("kind", "grantDetail").put("adjust", canAdjust).put("add", canAdd && available)
        .put("date", grant.fields.text("grantedOn").orEmpty()).put("notes", grant.fields.text("notes").orEmpty())
        .put("title", stringResource(R.string.grant_added, grant.fields.number("quantity") ?: 0))
        .put("balance", stringResource(R.string.grant_remaining, state.snapshot.remaining(grantId)))
        .put("wishes", rows).put("adjustments", adjustments).put("readOnly", !state.canWrite)
    PlanSheet(page, "wish.detail", onClose, onError) { action, data ->
        val id = data.optString("value")
        when (action) {
            "wish" -> if (canAdd && available) { wishId = null; mode = "wish" }
            "edit" -> if (id in edits) { wishId = id; mode = "wish" }
            "adjust" -> if (canAdjust) { wishId = null; mode = "adjust" }
            else -> commands[action to id]?.let { command ->
                repository.execute { listOf(wishAction(id, command)) }
            }
        }
    }
}
