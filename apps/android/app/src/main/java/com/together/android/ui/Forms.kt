package com.together.android.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.together.android.R
import com.together.domain.*
import com.together.protocol.*
import kotlinx.coroutines.*
import androidx.compose.runtime.saveable.rememberSaveable
import com.together.android.data.TogetherRepository
import org.json.JSONObject
import org.json.JSONArray

@Composable
internal fun FormSheet(
    title: Int,
    onClose: () -> Unit,
    tag: String = "form.sheet",
    onSave: (suspend () -> Unit)? = null,
    onError: (String) -> Unit = {},
    enabled: Boolean = true,
    saveLabel: Int = R.string.action_save,
    dismissible: Boolean = true,
    content: @Composable ColumnScope.() -> Unit,
) {
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    Dialog(
        onDismissRequest = { if (!busy && dismissible) onClose() },
        properties = DialogProperties(usePlatformDefaultWidth = false,
            dismissOnBackPress = dismissible && !busy, dismissOnClickOutside = dismissible && !busy),
    ) {
        Surface(
            shape = MaterialTheme.shapes.large,
            tonalElevation = 4.dp,
            modifier =
                Modifier.widthIn(max = 660.dp)
                    .fillMaxWidth(.96f)
                    .fillMaxHeight(.92f)
                    .imePadding()
                    .testTag(tag),
        ) {
            Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Text(stringResource(title), style = MaterialTheme.typography.headlineSmall)
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                    content = content,
                )
                HorizontalDivider()
                Row(
                    Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (dismissible) TextButton(
                        onClick = onClose,
                        enabled = !busy,
                        modifier = Modifier.testTag("sheet.close"),
                    ) {
                        Text(
                            stringResource(
                                if (onSave == null) R.string.action_close
                                else R.string.action_cancel
                            )
                        )
                    }
                    if (onSave != null)
                        Button(
                            enabled = enabled && !busy,
                            modifier = Modifier.testTag("sheet.save"),
                            onClick = {
                                if (!busy) {
                                    busy = true
                                    scope.launch {
                                        try {
                                            onSave()
                                            onClose()
                                        } catch (e: Exception) {
                                            if (e is CancellationException) throw e
                                            onError(
                                                (e as? ProtocolException)?.code
                                                    ?: "LOCAL_OPERATION_FAILED"
                                            )
                                        } finally {
                                            busy = false
                                        }
                                    }
                                }
                            },
                        ) {
                            Text(stringResource(saveLabel))
                        }
                }
            }
        }
    }
}

@Composable
internal fun Input(
    value: String,
    onChange: (String) -> Unit,
    label: Int,
    tag: String = "",
    lines: Int = 1,
    enabled: Boolean = true,
) {
    OutlinedTextField(
        value = value,
        onValueChange = onChange,
        label = { Text(stringResource(label)) },
        enabled = enabled,
        modifier = Modifier.fillMaxWidth().testTag(tag),
        singleLine = lines == 1,
        minLines = lines,
        maxLines = maxOf(lines, 6),
    )
}

@Composable
internal fun WebSheet(page: JSONObject, tag: String, onClose: () -> Unit,
                      nativeContent: (@Composable () -> Unit)? = null,
                      receive: (String) -> Unit) {
    // Dialog installs the activity's configuration. Keep the selected app language.
    val language = workspaceLanguage()
    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(shape = MaterialTheme.shapes.large, modifier = Modifier.widthIn(max = 660.dp)
            .fillMaxWidth(.96f).fillMaxHeight(.92f).imePadding().testTag(tag)) {
            if (nativeContent == null) TogetherWebView(page, language, receive) else nativeContent()
        }
    }
}

@Composable
internal fun planPage(state: TogetherRepository.State, type: String, values: JSONObject): JSONObject {
    val people = JSONArray()
    for (id in members(state)) people.put(JSONObject().put("value", id).put("label", memberName(state, id)))
    return JSONObject().put("kind", "editor").put("type", type).put("members", people)
        .put("values", values).put("readOnly", !state.canWrite)
}

// A distinct session per editor prevents messages left in an old WebView queue from saving a new form.
private class PlanSession {
    val token = uid()
    var busy = false
    var closed = false
    fun cancel(close: () -> Unit) {
        if (!busy && !closed) { closed = true; close() }
    }
}

@Composable
internal fun PlanSheet(page: JSONObject, tag: String, close: () -> Unit, error: (String) -> Unit,
                       nativeContent: (@Composable () -> Unit)? = null,
                       act: suspend (String, JSONObject) -> Unit) = key(tag) {
    val scope = rememberCoroutineScope()
    val session = remember { PlanSession() }
    val draft = rememberSaveable { mutableStateOf<String?>(null) }
    val restored = remember { draft.value?.let { JSONObject(it) } }
    if (restored != null) page.put("values", restored)
    val cancel = { if (!page.optBoolean("initial")) session.cancel(close) }
    WebSheet(page.put("token", session.token), tag, cancel, nativeContent) { raw ->
        val data = runCatching { JSONObject(raw) }.getOrNull() ?: return@WebSheet
        if (session.busy || session.closed || data.optString("token") != session.token) return@WebSheet
        when (val action = data.optString("action")) {
            "cancel", "close" -> cancel()
            "draft" -> draft.value = JSONObject(data.getString("value")).optJSONObject("values")?.toString()
            else -> if (!page.optBoolean("readOnly")) {
                session.busy = true
                scope.launch {
                    try {
                        act(action, data)
                        if (action == "save") { session.closed = true; close() }
                    } catch (e: Exception) {
                        if (e is CancellationException) throw e
                        error((e as? ProtocolException)?.code ?: "LOCAL_OPERATION_FAILED")
                    } finally { session.busy = false }
                }
            }
        }
    }
}

internal fun displayDateTime(millis: Long): String =
    java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.MEDIUM, java.text.DateFormat.SHORT)
        .format(java.util.Date(millis))
