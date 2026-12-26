package com.together.android.ui

import android.net.Uri
import org.json.JSONObject
import org.json.JSONArray
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.together.android.R
import com.together.android.data.TogetherRepository
import com.together.android.localization.AppLanguage
import com.together.domain.*
import com.together.protocol.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import kotlinx.serialization.json.jsonPrimitive

@Composable
private fun TogetherTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val colors =
        if (dark)
            darkColorScheme(
                primary = Color(0xFFE6A1B1),
                onPrimary = Color(0xFF451F2B),
                secondary = Color(0xFFD1A4B0),
                secondaryContainer = Color(0xFF51343D),
                onSecondaryContainer = Color(0xFFFFDBE5),
                background = Color(0xFF1B181A),
                surface = Color(0xFF242024),
                surfaceContainerLow = Color(0xFF241F22),
                surfaceContainer = Color(0xFF2A2428),
                surfaceContainerHigh = Color(0xFF342B30),
                surfaceContainerHighest = Color(0xFF3E343B),
            )
        else
            lightColorScheme(
                primary = Color(0xFFAD4F65),
                secondary = Color(0xFF855562),
                secondaryContainer = Color(0xFFF3DFE3),
                onSecondaryContainer = Color(0xFF44232C),
                background = Color(0xFFFBF7F0),
                surface = Color(0xFFFFFBF6),
                surfaceContainerLow = Color(0xFFFFF9F4),
                surfaceContainer = Color(0xFFF6EFE8),
                surfaceContainerHigh = Color(0xFFF0E8E0),
                surfaceContainerHighest = Color(0xFFE9E0DC),
            )
    MaterialTheme(
        colorScheme = colors,
        shapes = Shapes(medium = RoundedCornerShape(16.dp), small = RoundedCornerShape(12.dp)),
        content = content,
    )
}

private enum class Page(val label: Int) {
    Home(R.string.nav_home),
    Plans(R.string.nav_plans),
    Wishes(R.string.nav_wishes),
    Finances(R.string.nav_finances),
    Connection(R.string.nav_connection),
    Settings(R.string.nav_settings),
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TogetherApp(
    repository: TogetherRepository,
    language: AppLanguage? = null,
    onLanguageChange: ((AppLanguage) -> Unit)? = null,
) = TogetherTheme {
    val state by repository.state.collectAsStateWithLifecycle()
    var page by rememberSaveable { mutableStateOf(Page.Home) }
    var filter by rememberSaveable { mutableStateOf("pending") }
    LaunchedEffect(filter) {
        // Restore old Activity state into the unified task workspace.
        if (filter != "pending" && filter != "completed") filter = "pending"
    }
    var financeTab by rememberSaveable { mutableStateOf("reserves") }
    var modal by rememberSaveable { mutableStateOf<String?>(null) }
    var taskId by rememberSaveable { mutableStateOf<String?>(null) }
    var selectedId by rememberSaveable { mutableStateOf<String?>(null) }
    var financeEntryId by rememberSaveable { mutableStateOf<String?>(null) }
    var financeKind by rememberSaveable { mutableStateOf("expense") }
    var reply by rememberSaveable { mutableStateOf<String?>(null) }
    var automatic by remember { mutableStateOf(false) }
    var revealQueue by remember { mutableStateOf<List<String>>(emptyList()) }
    val snackbar = remember { SnackbarHostState() }
    val context = LocalContext.current
    val currentContext by rememberUpdatedState(context)
    var localError by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    fun perform(block: suspend () -> Unit) {
        scope.launch {
            try {
                block()
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                localError = (e as? ProtocolException)?.code ?: "LOCAL_OPERATION_FAILED"
            }
        }
    }
    fun show(name: String) {
        repository.noteInteraction()
        modal = name
    }
    fun navigate(p: Page) {
        repository.noteInteraction()
        page = p
    }
    fun editFinance(kind: String, entity: ProjectedEntity?) {
        financeKind = if (kind == "reserveEntry" && entity?.fields?.data("kind")?.jsonPrimitive?.content == "opening") "opening" else kind
        financeEntryId = entity?.id
        show("finance")
    }
    fun openGift(id: String, auto: Boolean = false) {
        val g = state.snapshot.gifts[id] ?: return
        if (!g.effective || g.entity.deletedAt != null) {
            modal = null
            return
        }
        if (
            !giftAssets(g).all {
                state.snapshot.entities[it]
                    ?.let(Asset::from)
                    ?.let(repository.mediaFiles::verified) == true
            }
        ) {
            localError = "MEDIA_PENDING"
            return
        }
        selectedId = id
        automatic = auto
        modal = "reveal"
    }
    LaunchedEffect(state.autoGifts, modal) {
        if (!state.requiresInitialSetup && modal == null && state.autoGifts.isNotEmpty() && repository.canPresentAutomatically()) {
            revealQueue = state.autoGifts
            openGift(revealQueue.first(), true)
        }
    }
    LaunchedEffect(state.snapshot.gifts, modal, selectedId) {
        if (
            modal == "reveal" &&
                state.snapshot.gifts[selectedId]?.let {
                    it.effective && it.entity.deletedAt == null
                } != true
        ) {
            revealQueue = emptyList()
            modal = null
        }
    }
    LaunchedEffect(Unit) {
        repository.state
            .map { s ->
                s.snapshot.changes
                    .filter {
                        it.deviceId != s.descriptor?.deviceId &&
                            it.resolution == "effective" &&
                            it.operationId !in s.notified &&
                            it.operationId !in s.reviewed
                    }
                    .take(32)
                    .map { it.operationId }
            }
            .filter { it.isNotEmpty() }
            .distinctUntilChanged()
            .collect { ids ->
                val message = currentContext.getString(R.string.notice_synced_changes, ids.size)
                val display = async {
                    snackbar.showSnackbar(
                        message,
                        currentContext.getString(R.string.action_changes),
                        duration = SnackbarDuration.Long,
                    )
                }
                snapshotFlow { snackbar.currentSnackbarData }.first { it != null }
                runCatching { repository.markNotified(ids.toSet()) }
                    .onFailure { localError = "LOCAL_OPERATION_FAILED" }
                if (display.await() == SnackbarResult.ActionPerformed) show("changes")
            }
    }
    val error = localError ?: state.error
    var setupRole by rememberSaveable(state.requiresInitialSetup) { mutableStateOf<String?>(null) }
    if (state.requiresInitialSetup && state.error == null && setupRole == null) {
        TogetherWebView { if (it == "boyfriend" || it == "girlfriend") setupRole = it }
        return@TogetherTheme
    }
    val session = remember(page, state.descriptor?.deviceId, state.requiresInitialSetup) { uid() }
    val usable = state.loaded && state.historyReady && state.descriptor != null && !state.requiresInitialSetup
    val active = usable || (state.loaded && page == Page.Connection && state.native != null && !state.requiresInitialSetup)
    val view = if (!active) {
        WorkspacePage(JSONObject().put("kind", "loading").put("state", stringResource(connectionStatus(state)))
            .put("error", if (state.loaded && state.descriptor == null) stringResource(R.string.guidance_identity_recovery) else null))
    } else when (page) {
        Page.Home -> homePage(state, repository, { taskId = it; show("task") }) { action ->
            when (action) {
                "pending", "upcoming" -> { filter = "pending"; navigate(Page.Plans) }
                "wishes" -> navigate(Page.Wishes)
                "gifts" -> show("gifts")
                "changes" -> show("changes")
            }
        }
        Page.Plans -> tasksPage(state, filter,
            onCreate = { taskId = null; show("task") },
            onFilter = { filter = it; repository.noteInteraction() },
            onEdit = { taskId = it.id; show("task") },
            onNext = { taskId = it.id; show("next") },
            onComplete = { task ->
                if (task.fields.text("status") != "completed" &&
                    state.snapshot.entities[task.fields.id("recurrenceRuleId")]?.fields?.text("mode") == "flexible") {
                    taskId = task.id
                    show("completeFlexible")
                } else perform { repository.completeTask(task) }
            },
            onDelete = { task -> perform { repository.deleteTask(task.id) } })
        Page.Wishes -> wishesPage(state, { show("grant") }, { selectedId = it.id; show("grantDetail") },
            { navigate(Page.Connection) })
        Page.Finances -> financesPage(state, financeTab, { financeTab = it; repository.noteInteraction() },
            ::editFinance, { show("financeSettings") }, { id -> perform { repository.dismissReminder(id) } })
        Page.Connection -> connectionPage(state, repository, { show("enrollment") }, ::perform)
        Page.Settings -> settingsPage(state, repository, language, onLanguageChange) { show("profile") }
    }
    val sections = JSONArray()
    for (item in Page.entries) sections.put(JSONObject().put("value", item.name).put("label", stringResource(item.label)))
    val chrome = JSONObject().put("sections", sections).put("current", page.name)
        .put("title", stringResource(if (page == Page.Home) R.string.app_name else page.label))
        .put("label", stringResource(R.string.action_navigation))
    if (usable) chrome.put("gifts", stringResource(R.string.action_gift_history))
        .put("changes", stringResource(R.string.action_changes))
        .put("gift", if (state.canWrite) stringResource(R.string.action_send_gift) else null)
    val screen = view.content.put("shell", chrome).put("token", session)
    // Reserve space in the scaffold while the notice is visible. A snackbar
    // overlay would intercept the WebView's bottom navigation on phones.
    Scaffold(bottomBar = {
        SnackbarHost(snackbar, Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom)))
    }) { inset ->
        Box(Modifier.fillMaxSize().padding(inset).imePadding()) {
            TogetherWebView(screen) { raw ->
                val command = runCatching { JSONObject(raw) }.getOrNull() ?: return@TogetherWebView
                if (modal != null || command.optString("token") != session) return@TogetherWebView
                val value = command.optString("value")
                when (command.optString("action")) {
                    "navigate" -> Page.entries.firstOrNull { it.name == value }?.let(::navigate)
                    "menu" -> if (usable && (value == "gifts" || value == "changes" || value == "gift" && state.canWrite)) {
                        reply = null
                        show(value)
                    }
                    else -> if (active) view.receive(command)
                }
            }
        }
    }
    when (if (state.requiresInitialSetup && state.error == null) "initialSetup" else modal) {
        "initialSetup" -> ProfileForm(state, repository, {}, { localError = it }, initialSetup = true, initialRole = setupRole)
        "task", "next", "completeFlexible" ->
            TaskForm(taskId, requireNotNull(modal), state, repository, { modal = null }, { localError = it })
        "grant" -> GrantForm(state, repository, { modal = null }, { localError = it })
        "grantDetail" ->
            selectedId?.let {
                GrantDetail(it, state, repository, { modal = null }, { localError = it })
            }
        "finance" -> FinanceForm(financeKind, financeEntryId?.let(state.snapshot.entities::get), state, repository,
            missing = financeEntryId != null && financeEntryId !in state.snapshot.entities) { modal = null }
        "financeSettings" -> FinanceForm("settings", null, state, repository) { modal = null }
        "profile" -> ProfileForm(state, repository, { modal = null }, { localError = it })
        "enrollment" -> EnrollmentSheet(state, repository, { modal = null }, { localError = it })
        "gift" -> GiftEditor(state, repository, { modal = null }, { localError = it }, reply)
        "gifts" ->
            GiftHistory(
                state,
                { modal = null },
                {
                    repository.noteInteraction()
                    openGift(it)
                },
                { id -> repository.execute { listOf(delete(id)) } },
                { localError = it },
            )
        "reveal" ->
            selectedId?.let {
                GiftReveal(
                    it,
                    automatic,
                    state,
                    repository,
                    {
                        if (revealQueue.size > 1) {
                            revealQueue = revealQueue.drop(1)
                            openGift(revealQueue.first(), true)
                        } else {
                            revealQueue = emptyList()
                            modal = null
                        }
                    },
                    { id ->
                        reply = id
                        revealQueue = emptyList()
                        show("gift")
                    },
                    { localError = it },
                )
            }
        "changes" ->
            ChangeHistory(
                    state,
                    { modal = null },
                    { localError = it },
                    onView = { event ->
                        when (event.entityType) {
                            "task",
                            "recurrenceRule" -> {
                                val selected =
                                    if (event.entityType == "task")
                                        state.snapshot.entities[event.entityId]
                                    else
                                        state.snapshot.of("task").firstOrNull {
                                            it.fields.id("recurrenceRuleId") == event.entityId &&
                                                it.deletedAt == null
                                        }
                                if (selected != null && selected.deletedAt == null) { taskId = selected.id; show("task") }
                                else {
                                    modal = null
                                    navigate(Page.Plans)
                                }
                            }
                            "wishGrant",
                            "wishItem",
                            "grantAdjustment" -> {
                                selectedId =
                                    state.snapshot.wishes[event.entityId]?.grantId
                                        ?: state.snapshot.entities[event.entityId]
                                            ?.fields
                                            ?.id("grantId")
                                        ?: event.entityId
                                show("grantDetail")
                            }
                            "profile" -> {
                                if (event.actorId == state.descriptor?.userId) show("profile")
                                else {
                                    modal = null
                                    navigate(Page.Home)
                                }
                            }
                            "loveGift" -> {
                                repository.noteInteraction()
                                openGift(event.entityId)
                            }
                            else -> {
                                val entity = state.snapshot.entities[event.entityId]
                                if (
                                    entity?.deletedAt == null &&
                                        entity?.base?.entityType in
                                            setOf(
                                                "reserveEntry",
                                                "expense",
                                                "dateEvent",
                                                "recurringBill",
                                            )
                                )
                                    editFinance(entity!!.base.entityType, entity)
                                else {
                                    modal = null
                                    navigate(Page.Finances)
                                }
                            }
                        }
                    },
                    repository = repository,
                )
    }
    if (error != null)
        AlertDialog(
            onDismissRequest = {
                localError = null
                repository.clearError()
            },
            text = { Text(stringResource(errorCopy(error))) },
            confirmButton = {
                TextButton(
                    onClick = {
                        localError = null
                        repository.clearError()
                    }
                ) {
                    Text(stringResource(R.string.action_close))
                }
            },
        )
}

@Composable
internal fun ChangeHistory(
    state: TogetherRepository.State,
    onClose: () -> Unit,
    onError: (String) -> Unit,
    onView: (ChangeEvent) -> Unit,
    repository: TogetherRepository,
) {
    var domain by rememberSaveable { mutableStateOf("all") }
    val matching =
        state.snapshot.changes.filter {
            domain == "all" || ChangeReview.domain(it.entityType) == domain
        }
    var page by rememberSaveable(domain) { mutableIntStateOf(0) }
    var events by remember(domain, page, state.snapshot.changes) { mutableStateOf<List<ChangeEvent>?>(null) }
    LaunchedEffect(domain, page, state.snapshot.changes) {
        events = try {
            repository.reviewPage(domain, page)
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            onError("LOCAL_OPERATION_FAILED")
            emptyList()
        }
    }
    val visible = events.orEmpty()
    val options = mapOf(
        "all" to R.string.filter_all, "task" to R.string.nav_plans,
        "wish" to R.string.nav_wishes, "finance" to R.string.nav_finances,
        "profile" to R.string.label_profile, "gift" to R.string.label_gift,
    )
    val filters = JSONArray()
    for ((value, label) in options) filters.put(JSONObject().put("value", value).put("label", stringResource(label)))
    val rows = JSONArray()
    for (event in visible) rows.put(changeRow(event, state))
    val more = (page + 1) * ChangeReview.PAGE_SIZE < matching.size
    val unread = visible.map { it.operationId }.toSet() - state.reviewed
    val data = JSONObject().put("kind", "changes").put("title", stringResource(R.string.action_changes))
        .put("filterLabel", stringResource(R.string.label_domain)).put("domain", domain).put("options", filters)
        .put("reviewed", unread.isEmpty()).put("review", stringResource(R.string.action_review))
        .put("loading", events == null).put("newer", stringResource(R.string.action_newer))
        .put("older", stringResource(R.string.action_older)).put("offset", page).put("more", more)
        .put("empty", stringResource(R.string.empty_changes)).put("open", stringResource(R.string.action_view))
        .put("rows", rows)
    PlanSheet(data, "changes.sheet", onClose, onError) { action, cmd ->
        val target = cmd.optString("value")
        when (action) {
            "domain" -> if (target in options) domain = target
            "open" -> visible.find { it.operationId == target }?.let(onView)
            "review" -> if (unread.isNotEmpty()) repository.markReviewed(unread)
            "newer" -> if (events != null && page > 0) page--
            "older" -> if (events != null && more) page++
        }
    }
}

@Composable
private fun changeRow(event: ChangeEvent, state: TogetherRepository.State): JSONObject {
    val type = when (event.entityType) {
        "task", "recurrenceRule" -> R.string.label_task
        "profile" -> R.string.label_profile
        "wishGrant", "wishItem", "grantAdjustment" -> R.string.label_wish
        "loveGift" -> R.string.label_gift
        else -> R.string.label_finance
    }
    val origin = when {
        event.actorId != state.descriptor?.userId -> R.string.label_partner
        event.deviceId == state.descriptor.deviceId -> R.string.label_you
        else -> R.string.label_other_device
    }
    val change = when {
        event.resolution == "superseded" -> R.string.status_superseded
        event.resolution == "partiallySuperseded" -> R.string.status_partially_superseded
        event.action == "create" -> R.string.status_created
        event.action == "delete" -> R.string.status_deleted
        else -> R.string.status_modified
    }
    val sync = when (state.operationStates[event.operationId]) {
        "converged" -> R.string.status_converged
        "remotePersisted" -> R.string.status_remote_persisted
        "pending" -> R.string.status_pending_sync
        else -> R.string.status_local_saved
    }
    val status = mutableListOf(stringResource(sync))
    if (event.operationId in state.reviewed) status.add(stringResource(R.string.status_reviewed))
    if (event.action == "confirmFulfillment" && state.snapshot.wishes[event.entityId]?.status == "fulfilled")
        status.add(stringResource(R.string.status_domain_confirmed))
    return JSONObject().put("id", event.operationId)
        .put("title", memberName(state, event.actorId) + " · " + stringResource(origin))
        .put("date", displayDateTime(event.createdAt))
        .put("detail", stringResource(type) + " · " + stringResource(change))
        .put("status", status.joinToString(" · ")).put("fields", changeValues(event, state))
}

@Composable
private fun changeValues(event: ChangeEvent, state: TogetherRepository.State): JSONArray {
    val fields = JSONArray()
    if (event.entityType == "loveGift") return fields
    if (
        event.entityType == "profile" &&
            listOf("avatarAssetId", "avatarData", "avatarCrop").any {
                event.before[it] != event.after[it]
            }
    )
        fields.put(JSONObject().put("label", stringResource(R.string.status_avatar_changed)))
    val labels =
        mapOf(
            "title" to R.string.label_title,
            "displayName" to R.string.label_profile,
            "notes" to R.string.label_notes,
            "description" to R.string.label_details,
            "amount" to R.string.label_amount,
            "payment" to R.string.label_payment,
            "quantity" to R.string.label_quantity,
            "delta" to R.string.label_quantity,
            "status" to R.string.label_status,
            "date" to R.string.label_date,
            "dueAt" to R.string.label_date,
            "grantedOn" to R.string.label_date,
            "relationshipLabel" to R.string.label_relationship,
            "assignedTo" to R.string.label_assignee,
            "category" to R.string.label_category,
            "mode" to R.string.label_recurrence,
            "unit" to R.string.label_unit,
            "interval" to R.string.label_every_n,
            "timeZoneIdentifier" to R.string.label_time_zone,
            "zone" to R.string.label_time_zone,
            "day" to R.string.label_month_day,
            "salaryDay" to R.string.label_salary_day,
            "depositDay" to R.string.label_planned_deposit,
        )
    for ((key, label) in labels) {
        val old = event.before[key]
        val new = event.after[key]
        if (old == new) continue
        val before = changeValue(key, old, state)
        val after = changeValue(key, new, state)
        if (before == null && after == null) continue
        fields.put(JSONObject().put("label", stringResource(label)).put("before", before).put("after", after))
    }
    return fields
}

@Composable
private fun changeValue(
    key: String,
    value: kotlinx.serialization.json.JsonObject?,
    state: TogetherRepository.State,
): String? {
    if (value == null || value == LogValue.nil) return null
    val raw = LogValue.string(value)
    if (key == "assignedTo" && raw != null) return memberName(state, raw)
    if (key == "relationshipLabel")
        return stringResource(
            when (Relationship.parse(raw)) {
                Relationship.BOYFRIEND -> R.string.role_boyfriend
                Relationship.GIRLFRIEND -> R.string.role_girlfriend
                else -> R.string.role_unknown
            }
        )
    if (key == "mode")
        return stringResource(
            if (raw == "flexible") R.string.label_flexible else R.string.label_regular
        )
    if (key == "unit")
        return stringResource(
            when (raw) {
                "week" -> R.string.label_weekly
                "month" -> R.string.label_monthly
                else -> R.string.label_daily
            }
        )
    if (key == "status")
        return stringResource(
            when (raw) {
                "pending" -> R.string.filter_pending
                "completed" -> R.string.filter_completed
                "open" -> R.string.status_wish_open
                "completionRequested" -> R.string.status_wish_requested
                "fulfilled" -> R.string.status_wish_fulfilled
                "conflict" -> R.string.status_conflict
                "provisional" -> R.string.status_provisional
                "reconciled" -> R.string.status_reconciled
                "skipped" -> R.string.status_skipped
                else -> R.string.label_status
            }
        )
    if (raw != null) return raw
    LogValue.long(value)?.let {
        return it.toString()
    }
    LogValue.long(value, "date")?.let {
        return java.time.format.DateTimeFormatter.ofLocalizedDateTime(
                java.time.format.FormatStyle.MEDIUM
            )
            .withLocale(androidx.compose.ui.platform.LocalConfiguration.current.locales[0])
            .withZone(java.time.ZoneId.systemDefault())
            .format(java.time.Instant.ofEpochMilli(it))
    }
    val bytes = LogValue.bytes(value) ?: return null
    val parsed = runCatching { Canonical.parse(bytes, 16384) }.getOrNull() ?: return null
    return when (key) {
        "amount" ->
            runCatching { Amount.from(parsed) }
                .getOrNull()
                ?.let {
                    "¥" +
                        Money.string(it.finalCNYMinor) +
                        if (it.currencyCode == "CNY") ""
                        else
                            " / " +
                                Money.string(it.originalMinor, it.currencyCode) +
                                " " +
                                it.currencyCode
                }
        "payment" -> {
            val payment = runCatching { Payment.from(parsed) }.getOrNull() ?: return null
            if (payment.kind == "reserves") stringResource(R.string.label_shared_reserves)
            else
                payment.userIds
                    .map { user ->
                        state.snapshot.entities[user]?.fields?.text("displayName")
                            ?: stringResource(
                                if (user == state.descriptor?.userId) R.string.label_you
                                else R.string.label_partner
                            )
                    }
                    .joinToString(" / ")
        }
        "date" -> runCatching { CivilDate.from(parsed).iso }.getOrNull()
        else -> null
    }
}

internal fun errorCopy(code: String) =
    when (code) {
        "INVALID_AMOUNT",
        "INVALID_RATE",
        "INVALID_CURRENCY",
        "MISSING_SETTLEMENT",
        "MISSING_RATE",
        "SETTLEMENT_MISMATCH",
        "AMOUNT_BOUNDS" -> R.string.error_amount
        "GIFT_QUOTA_USED" -> R.string.error_quota
        "CLOCK_MOVED_BACK" -> R.string.error_clock_back
        "NO_WISH_QUOTA" -> R.string.error_no_quota
        "RECORD_CHANGED" -> R.string.error_record_changed
        "MICROPHONE_DENIED",
        "MICROPHONE_UNAVAILABLE" -> R.string.error_mic
        "EXPORT_FORMAT_MISMATCH" -> R.string.error_export
        "MEDIA_STORAGE_FULL" -> R.string.error_media_storage
        "MEDIA_PENDING",
        "MEDIA_IO_ERROR",
        "UNSUPPORTED_MEDIA",
        "UNVERIFIED_MEDIA",
        "MEDIA_HASH_MISMATCH",
        "EMPTY_MEDIA" -> R.string.error_media
        "OFFER_EXPIRED" -> R.string.error_offer_expired
        "EXISTING_LOCAL_DATA" -> R.string.error_existing_data
        "IDENTITY_FILE_UNAVAILABLE",
        "IDENTITY_KEY_UNAVAILABLE",
        "IDENTITY_MISMATCH" -> R.string.error_identity
        "CONNECTION_FAILED",
        "P2P_CONNECT_TIMEOUT",
        "SERVICE_UNAVAILABLE" -> R.string.error_network
        "PARTNER_SERVICE_UPGRADE_REQUIRED" -> R.string.partner_service_upgrade
        "INVALID_INVITATION", "INVITATION_UNAVAILABLE" -> R.string.partner_invalid_invitation
        "PAIRING_FINISHING" -> R.string.partner_finishing
        "IDENTITY_CONFIRMATION_REQUIRED" -> R.string.partner_verify
        "INVALID_COMPLETION",
        "INVALID_OFFER",
        "INVALID_ENROLLMENT_REQUEST",
        "INVALID_GENESIS_SIGNATURES",
        "INVALID_JSON" -> R.string.error_invalid_file
        else -> R.string.error_generic
    }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun EnrollmentSheet(
    state: TogetherRepository.State,
    repository: TogetherRepository,
    onDismiss: () -> Unit,
    onError: (String) -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var offer by remember { mutableStateOf(state.offer) }
    var rawOffer by remember {
        mutableStateOf<ByteArray?>(state.offer?.let { Canonical.encode(it) })
    }
    var confirmed by rememberSaveable { mutableStateOf(false) }
    var name by rememberSaveable { mutableStateOf(android.os.Build.MODEL.take(80)) }
    var request by remember {
        mutableStateOf<ByteArray?>(state.request?.let { Canonical.encode(it) })
    }
    var busy by remember { mutableStateOf(false) }
    fun fail(e: Exception) {
        if (e is CancellationException) throw e
        onError((e as? ProtocolException)?.code ?: "INVALID_FILE")
    }
    suspend fun read(uri: Uri): ByteArray =
        withContext(Dispatchers.IO) {
            val input =
                context.contentResolver.openInputStream(uri)
                    ?: throw ProtocolException("INVALID_FILE")
            input.use { stream ->
                val out = java.io.ByteArrayOutputStream()
                val buffer = ByteArray(8192)
                while (true) {
                    val n = stream.read(buffer)
                    if (n < 0) break
                    requireProtocol(out.size() + n <= 524_288, "FILE_BOUNDS")
                    out.write(buffer, 0, n)
                }
                out.toByteArray()
            }
        }
    val requestFilename = stringResource(R.string.filename_device_request)
    val saveRequest =
        rememberLauncherForActivityResult(
            ActivityResultContracts.CreateDocument("application/json")
        ) { uri ->
            if (uri != null && request != null)
                scope.launch(Dispatchers.IO) {
                    try {
                        context.contentResolver.openOutputStream(uri, "wt")?.use {
                            it.write(request!!)
                        } ?: throw ProtocolException("FILE_WRITE_FAILED")
                    } catch (e: Exception) {
                        withContext(Dispatchers.Main) { fail(e) }
                    }
                }
        }
    val importOffer =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null)
                scope.launch {
                    try {
                        val bytes = read(uri)
                        val value = Canonical.parse(bytes).model<EnrollmentOffer>()
                        withContext(Dispatchers.IO) {
                            value.verify(
                                System.currentTimeMillis(),
                                com.together.android.BuildConfig.DEBUG,
                            )
                        }
                        rawOffer = bytes
                        offer = value
                        confirmed = false
                    } catch (e: Exception) {
                        fail(e)
                    }
                }
        }
    val importCompletion =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null)
                scope.launch {
                    busy = true
                    try {
                        repository.completeEnrollment(read(uri), confirmed)
                        onDismiss()
                    } catch (e: Exception) {
                        fail(e)
                    } finally {
                        busy = false
                    }
                }
        }
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("device.enrollment"),
    ) {
        Column(
            Modifier.imePadding().verticalScroll(rememberScrollState()).padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(
                stringResource(R.string.action_add_my_device),
                style = MaterialTheme.typography.headlineSmall,
            )
            if (offer == null) {
                Button(
                    onClick = {
                        importOffer.launch(arrayOf("application/json", "application/octet-stream"))
                    },
                    modifier = Modifier.testTag("device.importOffer"),
                ) {
                    Text(stringResource(R.string.action_import_offer))
                }
            } else {
                Text(
                    stringResource(R.string.label_verification_code),
                    style = MaterialTheme.typography.labelMedium,
                )
                Text(
                    offer!!.code,
                    fontFamily = FontFamily.Monospace,
                    style = MaterialTheme.typography.titleMedium,
                )
                offer!!
                    .body
                    .archive
                    .genesis
                    .body
                    .roots
                    .firstOrNull { it.deviceId == offer!!.body.issuerDeviceId }
                    ?.let {
                        Text(
                            it.fingerprint,
                            fontFamily = FontFamily.Monospace,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(
                        checked = confirmed,
                        onCheckedChange = { confirmed = it },
                        modifier = Modifier.testTag("device.confirmCode"),
                    )
                    Text(stringResource(R.string.confirm_identity), modifier = Modifier.weight(1f))
                }
                if (request == null) {
                    OutlinedTextField(
                        name,
                        { name = it },
                        label = { Text(stringResource(R.string.label_display_name)) },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Button(
                        enabled = confirmed && name.isNotBlank() && !busy,
                        onClick = {
                            scope.launch {
                                busy = true
                                try {
                                    request = repository.stageOffer(rawOffer!!, name, confirmed)
                                } catch (e: Exception) {
                                    fail(e)
                                } finally {
                                    busy = false
                                }
                            }
                        },
                    ) {
                        Text(stringResource(R.string.action_create_request))
                    }
                } else {
                    Text(stringResource(R.string.guidance_request))
                    val req =
                        remember(request) { Canonical.parse(request!!).model<EnrollmentRequest>() }
                    Text(
                        req.code,
                        fontFamily = FontFamily.Monospace,
                        style = MaterialTheme.typography.titleMedium,
                    )
                    Text(
                        req.body.device.fingerprint,
                        fontFamily = FontFamily.Monospace,
                        style = MaterialTheme.typography.bodySmall,
                    )
                    OutlinedButton(
                        onClick = { saveRequest.launch(requestFilename) },
                        enabled = !busy,
                        modifier = Modifier.testTag("device.exportRequest"),
                    ) {
                        Text(stringResource(R.string.action_export_request))
                    }
                    Button(
                        onClick = {
                            importCompletion.launch(
                                arrayOf("application/json", "application/octet-stream")
                            )
                        },
                        enabled = confirmed && !busy,
                        modifier = Modifier.testTag("device.importCompletion"),
                    ) {
                        Text(stringResource(R.string.action_import_completion))
                    }
                }
            }
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_close)) }
        }
    }
}
