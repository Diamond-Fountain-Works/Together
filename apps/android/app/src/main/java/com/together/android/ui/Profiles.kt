package com.together.android.ui

import android.util.Base64
import android.graphics.Bitmap
import androidx.core.graphics.scale
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import com.together.android.R
import com.together.android.BuildConfig
import com.together.android.data.*
import com.together.android.localization.AppLanguage
import com.together.domain.*
import com.together.protocol.*
import kotlinx.coroutines.*
import java.io.ByteArrayOutputStream
import org.json.JSONArray
import org.json.JSONObject

@Composable
internal fun avatarPreview(state: TogetherRepository.State, repository: TogetherRepository, profile: ProjectedEntity?,
    id: String? = profile?.fields?.id("avatarAssetId"), cleared: Boolean = false): String? {
    val asset = id?.let { state.staged[it] ?: state.snapshot.entities[it]?.let(Asset::from) }
    val legacy = if (cleared) null else profile?.fields?.get("avatarData")
    val transfer = id?.let { state.transfers[it]?.status }
    return key(id, legacy, cleared) {
        val preview by produceState<String?>(null, asset?.sha256, transfer) {
            value = withContext(Dispatchers.IO) {
                runCatching {
                    val bitmap = if (asset != null && repository.mediaFiles.verified(asset))
                        android.graphics.BitmapFactory.decodeFile(AndroidMedia.preview(repository.mediaFiles, asset).absolutePath)
                    else LogValue.bytes(legacy)?.let(AndroidMedia::legacyAvatar)
                    bitmap ?: return@runCatching null
                    val scale = minOf(1f, 160f/maxOf(bitmap.width, bitmap.height))
                    val thumb = bitmap.scale(maxOf(1,(bitmap.width*scale).toInt()), maxOf(1,(bitmap.height*scale).toInt()),true)
                    val out = ByteArrayOutputStream()
                    thumb.compress(Bitmap.CompressFormat.PNG,100,out)
                    if (thumb !== bitmap) thumb.recycle()
                    bitmap.recycle()
                    Base64.encodeToString(out.toByteArray(),Base64.NO_WRAP)
                }.getOrNull()
            }
        }
        preview
    }
}

@Composable
private fun people(state: TogetherRepository.State, repository: TogetherRepository): JSONArray {
    val result = JSONArray()
    for (id in members(state).sortedByDescending { it == state.descriptor?.userId }) {
        val p = state.snapshot.entities[id]
        result.put(JSONObject().put("name",memberName(state,id)).put("avatar",avatarPreview(state,repository,p))
            .put("placeholder",p?.fields?.text("displayName") == null)
            .put("role",p?.fields?.text("relationshipLabel") ?: "unknown"))
    }
    return result
}

@Composable
internal fun homePage(state: TogetherRepository.State, repository: TogetherRepository, openTask: (String) -> Unit, act: (String) -> Unit): WorkspacePage {
    val incoming = state.snapshot.gifts.values.count {
        it.effective && it.entity.deletedAt == null && it.entity.fields.id("recipientId") == state.descriptor?.userId &&
            state.presentations[it.id]?.openedAt == null
    }
    val totals = BusinessQueries.homeSummary(state.snapshot, state.now)
    val upcoming = JSONArray()
    for (task in totals.nearest) {
        upcoming.put(JSONObject().put("id", task.id).put("title", task.fields.text("title").orEmpty())
            .put("date", displayDateTime(requireNotNull(task.fields.date("dueAt")))))
    }
    val counts = JSONObject().put("pending",totals.pending).put("upcoming",totals.upcoming)
    if (state.snapshot.grantTotals.isNotEmpty()) counts.put("wishes",totals.remaining)
    val data = JSONObject().put("kind","home").put("people", people(state,repository)).put("counts",counts)
        .put("state",stringResource(connectionStatus(state))).put("online",state.connection=="connected")
        .put("upcoming", upcoming)
    if (incoming > 0) data.put("unread",stringResource(R.string.gift_unread_count,incoming))
    return WorkspacePage(data) { cmd ->
        val action = cmd.optString("action")
        if (action == "task") totals.nearest.find { it.id == cmd.optString("value") }?.let { openTask(it.id) }
        else act(action)
    }
}

@Composable
internal fun settingsPage(state: TogetherRepository.State, repository: TogetherRepository, language: AppLanguage?,
    change: ((AppLanguage) -> Unit)?, edit: () -> Unit): WorkspacePage {
    val context = LocalContext.current
    val local = requireNotNull(state.descriptor)
    val page = JSONObject().put("kind","account").put("people",people(state,repository))
        .put("identity",identityFields(context,local)).put("deviceName",local.displayName)
        .put("profile",stringResource(R.string.label_profile)).put("readOnly",!state.canWrite)
        .put("version",stringResource(R.string.label_version) + " " + BuildConfig.VERSION_NAME)
        .put("guidance",stringResource(R.string.guidance_identity_recovery))
    if (language != null && change != null) page.put("language",language.tag).put("languageLabel",stringResource(R.string.label_language))
        .put("languages",JSONArray(AppLanguage.entries.map { JSONObject().put("tag",it.tag).put("label",
            context.getString(if(it == AppLanguage.CHINESE) R.string.language_chinese else R.string.language_english)) }))
    return WorkspacePage(page) { cmd ->
        when (cmd.optString("action")) {
            "profile" -> if (state.canWrite) edit()
            "language" -> if (change != null) AppLanguage.entries.find { it.tag == cmd.optString("value") }?.let(change)
        }
    }
}

@Composable
internal fun ProfileForm(
    state: TogetherRepository.State,
    repository: TogetherRepository,
    onClose: () -> Unit,
    onError: (String) -> Unit,
    initialSetup: Boolean = false,
    initialRole: String? = null,
) {
    val profile = remember { state.snapshot.entities[state.descriptor!!.userId] }
    var name by rememberSaveable { mutableStateOf(profile?.fields?.text("displayName").orEmpty()) }
    var role by rememberSaveable {
        mutableStateOf(initialRole ?: profile?.fields?.text("relationshipLabel") ?: "unknown")
    }
    var avatar by rememberSaveable { mutableStateOf(profile?.fields?.id("avatarAssetId")) }
    var clearLegacy by rememberSaveable { mutableStateOf(false) }
    var importing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val picker =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null)
                scope.launch {
                    importing = true
                    try {
                        avatar = repository.importMedia(uri, "avatar").assetId
                    } catch (e: Exception) {
                        if (e is CancellationException) throw e
                        onError((e as? ProtocolException)?.code ?: "MEDIA_IO_ERROR")
                    } finally { importing = false }
                }
        }
    val own = JSONObject().put("name",name).put("role",role)
        .put("avatar",avatarPreview(state,repository,profile,avatar,clearLegacy))
    val page = JSONObject().put("kind","settings").put("people", JSONArray().put(own))
        .put("profileOnly",true).put("initial",initialSetup).put("importing",importing)
        .put("canRemove",avatar != null || !clearLegacy && LogValue.bytes(profile?.fields?.get("avatarData"))!=null)
        .put("guidance",stringResource(R.string.guidance_photo_metadata))
        .put("readOnly",!state.canWrite)
    PlanSheet(page,"profile.editor",onClose,onError) { action, cmd ->
        val value = cmd.optString("value")
        when(action) {
            "avatar" -> if (!importing) picker.launch(arrayOf("image/*"))
            "remove" -> if (!importing) { avatar=null; clearLegacy=true }
            "profileDraft" -> { name=value; role=cmd.getString("role") }
            "save" -> {
                val chosen = cmd.getString("role")
                requireProtocol(!importing && ProfileSetupPolicy.canSave(value,chosen,initialSetup),"INVALID_PROFILE")
                repository.saveProfile(value,chosen,avatar,profile,clearLegacy)
                if (initialSetup) repository.noteInteraction()
            }
        }
    }
}
