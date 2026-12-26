package com.together.android.ui

import androidx.compose.runtime.*
import androidx.compose.ui.res.stringResource
import com.together.android.R
import com.together.android.data.TogetherRepository
import com.together.domain.*
import com.together.protocol.*
import java.time.*
import org.json.JSONArray
import org.json.JSONObject

@Composable
internal fun tasksPage(
    state: TogetherRepository.State,
    filter: String,
    onCreate: () -> Unit,
    onFilter: (String) -> Unit,
    onEdit: (ProjectedEntity) -> Unit,
    onNext: (ProjectedEntity) -> Unit,
    onComplete: (ProjectedEntity) -> Unit,
    onDelete: (ProjectedEntity) -> Unit,
): WorkspacePage {
    val selectedFilter = if (filter == "completed") "completed" else "pending"
    val tasks = BusinessQueries.tasks(state.snapshot, selectedFilter, state.now)
    val rows = JSONArray()
    for (task in tasks) {
        val details = JSONArray()
        task.fields.date("dueAt")?.let {
            details.put(Instant.ofEpochMilli(it).atZone(ZoneId.systemDefault()).toLocalDateTime().toString())
        }
        task.fields.id("assignedTo")?.let { details.put(memberName(state, it)) }
        rows.put(JSONObject().put("id", task.id).put("title", task.fields.text("title").orEmpty())
            .put("notes", task.fields.text("notes").orEmpty()).put("details", details)
            .put("flexible", state.canWrite && state.snapshot.entities[task.fields.id("recurrenceRuleId")]?.fields?.text("mode") == "flexible")
            .put("scheduled", (task.fields.date("availableAt") ?: Long.MIN_VALUE) > state.now.toEpochMilli()))
    }
    val page = JSONObject().put("kind", "tasks").put("filter", selectedFilter)
        .put("search", "").put("readOnly", !state.canWrite)
        .put("create", state.canWrite && selectedFilter == "pending")
        .put("empty", stringResource(R.string.empty_tasks)).put("rows", rows)
    return WorkspacePage(page) { command ->
        if (command.optString("filter") != selectedFilter) return@WorkspacePage
        val value = command.optString("value")
        val action = command.optString("action")
        if (action == "filter" && value in listOf("pending", "completed")) onFilter(value)
        else if (action == "create" && state.canWrite && selectedFilter == "pending") onCreate()
        else if (action != "search") {
            val task = tasks.firstOrNull { it.id == value } ?: return@WorkspacePage
            when (action) {
                "open" -> onEdit(task)
                "next" -> if (state.canWrite && state.snapshot.entities[task.fields.id("recurrenceRuleId")]?.fields?.text("mode") == "flexible") onNext(task)
                "delete" -> if (state.canWrite) onDelete(task)
                "toggle" -> if (state.canWrite && (task.fields.date("availableAt") ?: Long.MIN_VALUE) <= state.now.toEpochMilli()) onComplete(task)
            }
        }
    }
}

@Composable
internal fun TaskForm(
    id: String?, mode: String, state: TogetherRepository.State, repository: TogetherRepository,
    onClose: () -> Unit, onError: (String) -> Unit,
) {
    val initial = remember(mode, id) { state }
    val entry = initial.snapshot.entities[id]
    if ((id != null || mode != "task") && (entry == null || state.snapshot.entities[id]?.let {
            it.deletedAt == null && it.base.entityType == "task"
        } != true)) {
        FormSheet(R.string.error_record_changed, onClose) {}
        return
    }
    val next = mode != "task"
    val rule = initial.snapshot.entities[entry?.fields?.id("recurrenceRuleId")]
    val f = rule?.fields
    val zone = remember { ZoneId.systemDefault() }
    val old = entry?.fields?.date(if (next) "nextAt" else "dueAt")
    val date = (old?.let { Instant.ofEpochMilli(it).atZone(zone).toLocalDateTime() }
        ?: initial.now.atZone(zone).toLocalDate().atTime(9, 0)).withNano(0).withSecond(0).toString()
    val values = JSONObject().put("hasDue", (old != null).toString()).put("date", date)
        .put("title", entry?.fields?.text("title").orEmpty()).put("notes", entry?.fields?.text("notes").orEmpty())
        .put("assigned", entry?.fields?.id("assignedTo").orEmpty()).put("zone", f?.text("timeZoneIdentifier") ?: zone.id)
        .put("mode", f?.text("mode") ?: "none").put("unit", f?.text("unit") ?: "day")
        .put("interval", (f?.number("interval") ?: 1).toString())
    val page = planPage(state, if (next) "next" else "task", values).put("editing", entry != null)
        .put("zoneLabel", stringResource(R.string.label_time_zone)).put("intervalLimit", 1000)
    if (next) page.put("saveLabel", stringResource(R.string.action_save))
    if (mode == "completeFlexible") page.put("laterLabel", stringResource(R.string.action_complete_later))
    PlanSheet(page, if (next) "task.next" else "task.editor", onClose, onError) { action, data ->
        if (action != "save") return@PlanSheet
        val due = when {
            mode != "next" && !data.getBoolean("hasDue") -> null
            old != null && data.getString("date") == date -> old
            else -> LocalDateTime.parse(data.getString("date")).atZone(zone).toInstant().toEpochMilli()
        }
        repository.execute {
            if (next) {
                val live = snapshot.entities[id] ?: throw ProtocolException("MISSING_RECORD")
                requireProtocol(live.deletedAt == null && live.fields.text("status") == entry?.fields?.text("status"),
                    "MISSING_RECORD")
                if (mode == "completeFlexible") completion(live, due) else listOf(setNext(live, requireNotNull(due)))
            } else {
                val repeat = if (data.getString("mode") == "none") null else BusinessCommands.Repeat(
                    data.getString("mode"), data.getString("unit"), data.getString("interval").toInt(), data.getString("zone"))
                task(id, data.getString("title"), data.getString("notes"), data.getString("assigned").ifBlank { null },
                    due, repeat, entry, rule)
            }
        }
    }
}

internal fun members(s: TogetherRepository.State) =
    s.authorization?.members?.sorted() ?: listOfNotNull(s.descriptor?.userId)

@Composable
internal fun memberName(s: TogetherRepository.State, id: String): String =
    s.snapshot.entities[id]?.fields?.text("displayName")
        ?: stringResource(
            if (id == s.descriptor?.userId) R.string.label_you else R.string.label_partner
        )
