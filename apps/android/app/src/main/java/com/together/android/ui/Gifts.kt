package com.together.android.ui

import android.Manifest
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.*
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.*
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.together.android.R
import com.together.android.data.*
import com.together.domain.*
import com.together.protocol.*
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.*
import kotlinx.coroutines.*

@Composable
internal fun AssetPreview(asset: Asset, repository: TogetherRepository, avatar: Boolean = false) {
    var bitmap by remember(asset.sha256) { mutableStateOf<android.graphics.Bitmap?>(null) }
    var previewAttempted by remember(asset.sha256) { mutableStateOf(false) }
    LaunchedEffect(asset.sha256) {
        bitmap =
            withContext(Dispatchers.IO) {
                runCatching {
                        android.graphics.BitmapFactory.decodeFile(
                            AndroidMedia.preview(repository.mediaFiles, asset).absolutePath
                        )
                    }
                    .getOrNull()
            }
        previewAttempted = true
    }
    if (bitmap == null && avatar) {
        Surface(shape = CircleShape, color = MaterialTheme.colorScheme.secondaryContainer,
            modifier = Modifier.size(64.dp)) {
            Box(contentAlignment = Alignment.Center) {
                Icon(Icons.Outlined.Person, contentDescription = stringResource(R.string.label_avatar))
            }
        }
    } else if (bitmap == null && previewAttempted) {
        Text(stringResource(R.string.status_preview_unavailable),
            style = MaterialTheme.typography.bodySmall, modifier = Modifier.testTag("media.preview.unavailable"))
    }
    bitmap?.let {
        Image(
            it.asImageBitmap(),
            contentDescription =
                stringResource(if (avatar) R.string.label_avatar else R.string.label_photo),
            contentScale = if (avatar) ContentScale.Crop else ContentScale.Fit,
            modifier =
                if (avatar) Modifier.size(64.dp).clip(CircleShape)
                else Modifier.fillMaxWidth().heightIn(max = 360.dp),
        )
    }
}

@Composable
internal fun ProfileAvatar(
    user: String,
    state: TogetherRepository.State,
    repository: TogetherRepository,
) {
    val profile = state.snapshot.entities[user]
    val asset =
        profile?.fields?.id("avatarAssetId")?.let { state.snapshot.entities[it]?.let(Asset::from) }
    if (asset != null && repository.mediaFiles.verified(asset)) {
        AssetPreview(asset, repository, true)
        return
    }
    // Protocol 3 cached thumbnails are bounded by the legacy domain validator.
    val legacy = profile?.fields?.get("avatarData")?.let(LogValue::bytes)
    var bitmap by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    LaunchedEffect(profile?.fields?.get("avatarData")) {
        bitmap = withContext(Dispatchers.IO) { legacy?.let(AndroidMedia::legacyAvatar) }
    }
    val renderedBitmap = bitmap
    if (renderedBitmap != null)
        Image(
            renderedBitmap.asImageBitmap(),
            stringResource(R.string.label_avatar),
            contentScale = ContentScale.Crop,
            modifier = Modifier.size(64.dp).clip(CircleShape),
        )
    else
        Surface(
            shape = CircleShape,
            color = MaterialTheme.colorScheme.secondaryContainer,
            modifier = Modifier.size(64.dp),
        ) {
            Box(contentAlignment = Alignment.Center) {
                Icon(
                    Icons.Outlined.Person,
                    stringResource(R.string.label_avatar),
                    tint = MaterialTheme.colorScheme.onSecondaryContainer,
                )
            }
        }
}

@Composable
internal fun AudioPlayer(file: File, onError: (String) -> Unit) {
    var player by remember(file.absolutePath) { mutableStateOf<MediaPlayer?>(null) }
    var ready by remember { mutableStateOf(false) }
    var playing by remember { mutableStateOf(false) }
    var position by remember { mutableIntStateOf(0) }
    var duration by remember { mutableIntStateOf(0) }
    val owner = LocalLifecycleOwner.current
    DisposableEffect(file.absolutePath, owner) {
        ready = false
        playing = false
        position = 0
        duration = 0
        val p = MediaPlayer()
        player = p
        p.setOnPreparedListener {
            ready = true
            duration = it.duration
        }
        p.setOnCompletionListener {
            playing = false
            position = duration
        }
        p.setOnErrorListener { _, _, _ ->
            ready = false
            playing = false
            onError("UNSUPPORTED_MEDIA")
            true
        }
        try {
            p.setDataSource(file.absolutePath)
            p.prepareAsync()
        } catch (e: Exception) {
            onError("UNSUPPORTED_MEDIA")
        }
        val observer = LifecycleEventObserver { _, event ->
            if (
                event == Lifecycle.Event.ON_STOP &&
                    ready &&
                    runCatching { p.isPlaying }.getOrDefault(false)
            ) {
                runCatching { p.pause() }
                playing = false
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose {
            owner.lifecycle.removeObserver(observer)
            p.release()
            player = null
        }
    }
    LaunchedEffect(playing) {
        while (playing) {
            delay(250)
            position = runCatching { player?.currentPosition ?: 0 }.getOrDefault(0)
        }
    }
    Column {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Button(
                enabled = ready,
                onClick = {
                    player?.let {
                        if (playing) it.pause() else it.start()
                        playing = !playing
                    }
                },
                modifier = Modifier.testTag("audio.play"),
            ) {
                Text(stringResource(if (playing) R.string.action_pause else R.string.action_play))
            }
            Text(audioTime(position) + " / " + audioTime(duration), Modifier.padding(start = 12.dp))
        }
        Slider(
            value = position.toFloat().coerceIn(0f, maxOf(duration, 1).toFloat()),
            onValueChange = {
                position = it.toInt()
                player?.seekTo(position)
            },
            enabled = ready,
            valueRange = 0f..maxOf(duration, 1).toFloat(),
        )
    }
}

private fun audioTime(ms: Int) =
    java.lang.String.format(java.util.Locale.ROOT, "%d:%02d", ms / 60000, ms / 1000 % 60)

@Suppress("DEPRECATION")
private class Recorder(private val context: android.content.Context) {
    var recorder: MediaRecorder? = null
    var file: File? = null

    fun start() {
        val f = File(context.cacheDir, "record-${uid()}.m4a")
        val r = MediaRecorder()
        try {
            r.setAudioSource(MediaRecorder.AudioSource.MIC)
            r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            r.setOutputFile(f.absolutePath)
            r.prepare()
            r.start()
            recorder = r
            file = f
        } catch (e: Exception) {
            r.release()
            f.delete()
            throw e
        }
    }

    fun stop(): File {
        val r = recorder ?: throw ProtocolException("RECORDING_NOT_STARTED")
        try {
            r.stop()
            return file!!
        } finally {
            r.release()
            recorder = null
        }
    }

    fun dispose() {
        recorder?.let {
            runCatching { it.stop() }
            it.release()
        }
        recorder = null
    }
}

@Composable
internal fun GiftEditor(
    state: TogetherRepository.State,
    repository: TogetherRepository,
    onClose: () -> Unit,
    onError: (String) -> Unit,
    reply: String? = null,
) {
    var text by rememberSaveable { mutableStateOf(state.draft.text) }
    var photo by rememberSaveable { mutableStateOf(state.draft.photoAssetId) }
    var audio by rememberSaveable { mutableStateOf(state.draft.audioAssetId) }
    var sent by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val recorder = remember { Recorder(context) }
    var recording by remember { mutableStateOf(false) }
    var paused by remember { mutableStateOf(false) }
    var pendingImport by remember { mutableStateOf<Job?>(null) }
    var importing by remember { mutableStateOf(false) }
    fun draft() = GiftDraft(text, audio, photo, reply ?: state.draft.replyToGiftId)
    fun run(block: suspend () -> Unit): Job = scope.launch {
        try {
            block()
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            onError((e as? ProtocolException)?.code ?: "MEDIA_IO_ERROR")
        }
    }
    fun import(uri: android.net.Uri, type: String) {
        if (importing) return
        importing = true
        pendingImport = run {
            try {
                val id = repository.importMedia(uri, type).assetId
                if (type == "photo") photo = id else audio = id
                repository.saveDraft(draft())
            } finally {
                importing = false
            }
        }
    }
    fun stop() {
        if (!recording) return
        recording = false
        importing = true
        pendingImport = run {
            val file = try { recorder.stop() } catch (e: Exception) { importing = false; throw e }
            try {
                val a = repository.importRecorded(file)
                audio = a.assetId
                repository.saveDraft(draft())
            } finally {
                file.delete()
                importing = false
            }
        }
    }
    val latestStop by rememberUpdatedState(newValue = { stop() })
    val lifecycle = LocalLifecycleOwner.current
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP) latestStop()
        }
        lifecycle.lifecycle.addObserver(observer)
        onDispose {
            lifecycle.lifecycle.removeObserver(observer)
            recorder.dispose()
        }
    }
    val permission =
        rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { allowed ->
            if (allowed) {
                try {
                    recorder.start()
                    recording = true
                    paused = false
                } catch (e: Exception) {
                    onError("MICROPHONE_UNAVAILABLE")
                }
            } else onError("MICROPHONE_DENIED")
        }
    val photoPicker =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null) import(uri, "photo")
        }
    val audioPicker =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null) import(uri, "audio")
        }
    val me = state.descriptor!!.userId
    val zone =
        state.authorization?.archive?.genesis?.body?.sharedTimeZoneIdentifier
            ?: ZoneId.systemDefault().id
    val used = state.snapshot.giftUsed(me, dayKey(state.now, zone))
    val partner = members(state).firstOrNull { it != me }
    var sending by remember { mutableStateOf(false) }
    var closing by remember { mutableStateOf(false) }
    val length = text.graphemeCount()
    val invalid = length > 4000 || text.toByteArray().size > 16000
    LaunchedEffect(text, audio, photo, sending, sent, closing) {
        if (sent || sending || closing || invalid) return@LaunchedEffect
        delay(350)
        try {
            repository.saveDraft(draft())
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            onError("MEDIA_IO_ERROR")
        }
    }
    fun close() {
        if (sent || sending || closing) return
        closing = true
        if (recording) stop()
        run {
            try {
                pendingImport?.join()
                repository.saveDraft(draft())
                onClose()
            } finally { closing = false }
        }
    }
    val session = remember { uid() }
    val relation = Relationship.parse(partner?.let { state.snapshot.entities[it]?.fields?.text("relationshipLabel") })
    val prompt = when (relation) {
        Relationship.BOYFRIEND -> R.string.gift_prompt_boy
        Relationship.GIRLFRIEND -> R.string.gift_prompt_girl
        else -> R.string.gift_prompt_unknown
    }
    val canSend = partner != null && !used && !sent && !sending && !closing && !invalid && state.canWrite
    val page = JSONObject().put("kind","giftEditor").put("token", session)
        .put("title",stringResource(R.string.action_send_gift)).put("prompt",stringResource(prompt))
        .put("text",text).put("hint",stringResource(R.string.gift_input_hint)).put("counter","$length / 4000")
        .put("photo",stringResource(R.string.action_add_photo)).put("audio",stringResource(R.string.action_import_audio))
        .put("record",stringResource(R.string.action_record_audio)).put("stop",stringResource(R.string.action_stop_recording))
        .put("pause",stringResource(R.string.action_pause)).put("resume",stringResource(R.string.action_resume))
        .put("save",stringResource(R.string.action_send_with_love)).put("close",stringResource(R.string.action_close))
        .put("recording",recording).put("paused",paused).put("busy",importing || sending || closing)
        .put("invalid",invalid).put("hasMedia",photo != null || audio != null).put("canSend",canSend)
    if (used) page.put("status",stringResource(R.string.gift_quota_used))
    if (partner == null) page.put("status",stringResource(R.string.guidance_partner_needed))
    fun handle(raw: String) {
        val msg = runCatching { JSONObject(raw) }.getOrNull() ?: return
        if (msg.optString("token") != session || sent || sending || closing) return
        when (msg.optString("action")) {
            "text" -> text = msg.optString("value")
            "close" -> close()
            "photo" -> if (!recording && !importing) photoPicker.launch(arrayOf("image/*"))
            "audio" -> if (!recording && !importing) audioPicker.launch(arrayOf("audio/*"))
            "record" -> if (!recording && !importing) permission.launch(Manifest.permission.RECORD_AUDIO)
            "stop" -> stop()
            "pause" -> if (recording) {
                try {
                    if (paused) recorder.recorder?.resume() else recorder.recorder?.pause()
                    paused = !paused
                } catch (e: Exception) { onError("MICROPHONE_UNAVAILABLE") }
            }
            "send" -> if (canSend && !recording && !importing && msg.optString("value") == text &&
                (text.isNotBlank() || photo != null || audio != null)) {
                sending = true
                run {
                    try {
                        repository.sendGift(draft())
                        sent = true
                        onClose()
                    } finally { sending = false }
                }
            }
        }
    }
    WebSheet(page, "gift.editor", { if (!sending) close() }, nativeContent = {
        Column {
            Box(Modifier.weight(1f)) { TogetherWebView(page, receive = ::handle) }
            if (photo != null || audio != null) Column(
                Modifier.heightIn(max = 160.dp).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)
            ) {
                photo?.let { id ->
                    (state.staged[id] ?: state.snapshot.entities[id]?.let(Asset::from))?.let { asset ->
                        AssetPreview(asset, repository)
                        Text(
                            stringResource(R.string.guidance_photo_metadata),
                            style = MaterialTheme.typography.bodySmall,
                        )
                        TextButton(onClick = { photo = null }) {
                            Text(stringResource(R.string.action_remove_photo))
                        }
                    }
                }
                audio?.let { id ->
                    (state.staged[id] ?: state.snapshot.entities[id]?.let(Asset::from))?.let { asset ->
                        AudioPlayer(repository.mediaFiles.original(asset), onError)
                        TextButton(onClick = { audio = null }) {
                            Text(stringResource(R.string.action_remove_audio))
                        }
                    }
                }
            }
        }
    }, receive = ::handle)
}

@Composable
internal fun GiftHistory(
    state: TogetherRepository.State,
    onClose: () -> Unit,
    onOpen: (String) -> Unit,
    onDelete: suspend (String) -> Unit,
    onError: (String) -> Unit,
) {
    val gifts = state.snapshot.gifts.values.filter { it.effective && it.entity.deletedAt == null }
        .sortedByDescending { it.entity.fields.date("sentAt") }
    val rows = JSONArray()
    val remove = stringResource(R.string.action_delete)
    val owner = state.descriptor?.userId
    for (gift in gifts) {
        val sender = gift.entity.fields.id("senderId") ?: continue
        val status = if (sender == owner) {
            if (gift.id in state.giftSynced) R.string.status_gift_synced else R.string.status_pending_sync
        } else {
            if (state.presentations[gift.id]?.openedAt == null) R.string.status_unopened else R.string.status_opened
        }
        rows.put(JSONObject().put("id", gift.id).put("title", memberName(state, sender))
            .put("date", displayDateTime(gift.entity.fields.date("sentAt") ?: continue))
            .put("status", stringResource(status)).put("remove", remove.takeIf { sender == owner && state.canWrite }))
    }
    val data = JSONObject().put("kind", "giftHistory").put("title", stringResource(R.string.action_gift_history))
        .put("empty", stringResource(R.string.empty_gifts)).put("open", stringResource(R.string.action_view_gift))
        .put("remove", remove).put("rows", rows)
    PlanSheet(data, "gift.history", onClose, onError) { action, cmd ->
        val gift = gifts.find { it.id == cmd.optString("value") } ?: return@PlanSheet
        when (action) {
            "open" -> onOpen(gift.id)
            "delete" -> if (owner != null && gift.entity.fields.id("senderId") == owner && state.canWrite)
                onDelete(gift.id)
        }
    }
}

@Composable
internal fun GiftReveal(
    id: String,
    automatic: Boolean,
    state: TogetherRepository.State,
    repository: TogetherRepository,
    onClose: () -> Unit,
    onReply: (String) -> Unit,
    onError: (String) -> Unit,
) {
    val gift =
        state.snapshot.gifts[id]?.takeIf { it.effective && it.entity.deletedAt == null } ?: return
    val own = gift.entity.fields.id("senderId") == state.descriptor!!.userId
    var opened by rememberSaveable(id) { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val sender = gift.entity.fields.id("senderId")!!
    val label =
        Relationship.parse(state.snapshot.entities[sender]?.fields?.text("relationshipLabel"))
    fun run(block: suspend () -> Unit) {
        scope.launch {
            try {
                block()
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                onError((e as? ProtocolException)?.code ?: "MEDIA_IO_ERROR")
            }
        }
    }
    LaunchedEffect(id) {
        withFrameNanos {}
        if (!own)
            runCatching { repository.presentedGift(id, automatic) }
                .onFailure {
                    onError("INVALID_GIFT")
                    onClose()
                }
    }
    @Composable
    fun OpenedGift() {
        val hasText = !gift.entity.fields.text("textContent").isNullOrBlank()
        val title =
            if (own) R.string.label_sent_gift
            else
                when (label) {
                    Relationship.BOYFRIEND ->
                        if (hasText) R.string.gift_title_boy_text else R.string.gift_title_boy_media
                    Relationship.GIRLFRIEND ->
                        if (hasText) R.string.gift_title_girl_text else R.string.gift_title_girl_media
                    else ->
                        if (hasText) R.string.gift_title_unknown_text
                        else R.string.gift_title_unknown_media
                }
        val photo =
            gift.entity.fields.id("photoAssetId")?.let { state.snapshot.entities[it]?.let(Asset::from) }
        val save =
            rememberLauncherForActivityResult(
                ActivityResultContracts.CreateDocument(
                    photo?.let {
                        android.webkit.MimeTypeMap.getSingleton()
                            .getMimeTypeFromExtension(it.fileExtension)
                    } ?: "application/octet-stream"
                )
            ) { uri ->
                if (uri != null && photo != null)
                    run {
                        withContext(Dispatchers.IO) {
                            var name = ""
                            context.contentResolver
                                .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                                ?.use { if (it.moveToFirst()) name = it.getString(0).orEmpty() }
                            requireProtocol(
                                name.endsWith("." + photo.fileExtension, true),
                                "EXPORT_FORMAT_MISMATCH",
                            )
                            val out =
                                context.contentResolver.openOutputStream(uri, "w")
                                    ?: throw ProtocolException("MEDIA_IO_ERROR")
                            repository.mediaFiles.export(photo, out)
                        }
                    }
            }
        val letter = JSONObject().put("kind","openedGift").put("token",id)
            .put("title",stringResource(title)).put("sender",memberName(state,sender))
            .put("avatar",avatarPreview(state,repository,state.snapshot.entities[sender]))
            .put("date", displayDateTime(gift.entity.fields.date("sentAt")!!))
            .put("close",stringResource(R.string.action_close))
            .put("received",stringResource(R.string.action_gift_received))
        if (hasText) letter.put("text",gift.entity.fields.text("textContent"))
        if (!own) letter.put("reply",stringResource(R.string.action_reply_love)).put("ending",
            stringResource(when (label) {
                Relationship.BOYFRIEND -> R.string.gift_ending_boy
                Relationship.GIRLFRIEND -> R.string.gift_ending_girl
                else -> R.string.gift_ending_unknown
            }))
        Column {
            Box(Modifier.weight(1f)) {
                TogetherWebView(letter) { raw ->
                    val command = runCatching { JSONObject(raw) }.getOrNull() ?: return@TogetherWebView
                    if (opened && command.optString("token") == id) when (command.optString("action")) {
                        "reply" -> if (!own) onReply(id)
                        "close" -> onClose()
                        else -> Unit
                    }
                }
            }
            if (photo != null || gift.entity.fields.id("audioAssetId") != null) Column(
                Modifier.heightIn(max = 200.dp).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)
            ) {
                gift.entity.fields
                    .id("audioAssetId")
                    ?.let { state.snapshot.entities[it]?.let(Asset::from) }
                    ?.let { asset ->
                        if (repository.mediaFiles.verified(asset))
                            AudioPlayer(repository.mediaFiles.original(asset), onError)
                        else Text(stringResource(R.string.status_media_pending))
                    }
                photo?.let { asset ->
                    if (repository.mediaFiles.verified(asset)) {
                        AssetPreview(asset, repository)
                        OutlinedButton(
                            onClick = {
                                val name =
                                    asset.originalFilename
                                        .substringAfterLast('/')
                                        .substringAfterLast('\\')
                                        .substringBeforeLast('.') +
                                        "." +
                                        asset.fileExtension
                                save.launch(name)
                            },
                            modifier = Modifier.testTag("gift.savePhoto"),
                        ) {
                            Text(stringResource(R.string.action_save_photo))
                        }
                    } else Text(stringResource(R.string.status_media_pending))
                }
            }
        }
    }

    // Keep one dialog throughout the reveal so the workspace cannot flash
    // between the outgoing WebView and the incoming native media controls.
    val envelope = JSONObject().put("kind", "sealedGift").put("id", id)
        .put("title", stringResource(R.string.gift_sealed_title)).put("intro", memberName(state, sender))
        .put("open", stringResource(R.string.action_open_gift))
    val content: (@Composable () -> Unit)? = if (opened) { { OpenedGift() } } else null
    key(id) {
        PlanSheet(envelope, "gift.reveal", onClose, onError, content) { action, cmd ->
            if (!opened && action == "open" && cmd.optString("value") == id) {
                repository.openedGift(id)
                opened = true
            }
        }
    }
}
