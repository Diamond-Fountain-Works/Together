package com.together.android.ui

import androidx.compose.runtime.*
import android.content.ClipboardManager
import androidx.compose.ui.platform.LocalContext
import android.content.ClipData
import com.together.android.R
import com.together.android.data.TogetherRepository
import com.together.protocol.*
import java.time.*
import java.time.format.DateTimeFormatter
import org.json.JSONArray
import org.json.JSONObject

internal fun connectionStatus(s: TogetherRepository.State) =
        if (s.descriptor == null) R.string.error_identity
        else if (s.authorization?.devices?.get(s.descriptor.deviceId)?.active == false)
            R.string.status_revoked
        else if (!s.historyReady && s.native != null) R.string.status_restoring_history
        else if (s.authorization == null) when (s.native?.stage) {
            "creating", "connecting", "authenticating" -> R.string.status_connecting
            "waiting", "verifying" -> R.string.status_waiting
            "confirming", "syncing" -> R.string.status_syncing
            else -> R.string.status_local
        }
        else if (!s.historyReady) R.string.status_restoring_history
        else
            when (s.connection) {
                "connecting" -> R.string.status_connecting
                "waiting" -> R.string.status_waiting
                "syncing" -> R.string.status_syncing
                "connected" -> R.string.status_connected
                else -> R.string.status_offline
            }

internal fun identityFields(context: android.content.Context, d: DeviceDescriptor) = JSONArray().apply {
    for ((key,value) in listOf(R.string.label_user to d.userId, R.string.label_device to d.deviceId,
        R.string.label_fingerprint to d.fingerprint)) put(JSONObject().put("label", context.getString(key)).put("value", value))
}

@Composable
internal fun connectionPage(state: TogetherRepository.State, repository: TogetherRepository, enroll: () -> Unit,
    perform: (suspend () -> Unit) -> Unit): WorkspacePage {
    val context = LocalContext.current
    val clipboard = context.getSystemService(ClipboardManager::class.java)
    val native = state.native
    val legacy = state.partnerPairing
    val auth = state.authorization
    val local = state.descriptor
    val stage = native?.stage ?: legacy.stage
    val code = if (native == null) legacy.verificationCode else native.verificationCode
    val peer = if (native == null) legacy.peer?.descriptor else native.peer
    val invitation = if (native == null) legacy.invitation?.code else native.invitation
    val canJoin = auth == null && code == null && native?.offline != true &&
        stage !in setOf("creating", "connecting", "joining", "authenticating", "confirming", "syncing", "waiting")
    var pasted by remember { mutableStateOf<JSONObject?>(null) }
    val revocable = mutableSetOf<String>()
    val data = JSONObject().put("kind","connection").put("canCancelVerification", false)
        .put("canRetryConnection", true).put("showPath", true).put("invitationLimit", if (native == null) 64 else null).put("state",context.getString(connectionStatus(state)))
        .put("online",state.connection == "connected").put("paired", auth != null).put("canJoin",canJoin)
        .put("busy",stage in setOf("creating","connecting","joining","authenticating","confirming","syncing"))
        .put("retry",context.getString(R.string.action_retry))
    if (auth == null) {
        data.put("joinLabel", context.getString(R.string.partner_join)).put("codeLabel",context.getString(R.string.partner_code))
            .put("createLabel", context.getString(R.string.partner_create))
        if (code != null && peer != null) {
            data.put("verification",code).put("fingerprint",peer.fingerprint)
                .put("name",native?.peerDisplayName ?: legacy.peer?.profileName ?: peer.displayName)
                .put("canVerify",stage == "verifying").put("verifyLabel",context.getString(R.string.partner_verify))
                .put("confirmLabel",context.getString(R.string.partner_confirm))
            if (stage == "confirming" || stage == "syncing") data.put("waiting",context.getString(
                if (stage == "confirming") R.string.partner_wait_confirmation else R.string.partner_finishing))
        } else if (invitation != null) {
            data.put("invitation",invitation).put("waiting",context.getString(R.string.partner_wait_join))
                .put("canCancel",native != null && stage == "waiting").put("copyLabel", context.getString(R.string.partner_copy))
            if (native == null) legacy.invitation?.let {
                val end = Instant.ofEpochMilli(it.expiresAt).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("MM-dd HH:mm"))
                data.put("expires",context.getString(R.string.partner_expiry,end))
            }
        }
        if (native == null) {
            if (local != null) data.put("identity",identityFields(context,local)).put("enroll",context.getString(R.string.action_add_my_device))
                .put("guidance",context.getString(R.string.guidance_add_device))
            legacy.error?.let { data.put("pairError",context.getString(if (it == "PARTNER_SERVICE_UPGRADE_REQUIRED")
                R.string.partner_service_upgrade else errorCopy(it))) }
        }
    } else {
        val devices = JSONArray()
        for (device in auth.devices.values.sortedBy { it.descriptor.deviceId }) {
            val d = device.descriptor
            if (native == null && device.active && local != null && auth.root(local.userId)?.deviceId == local.deviceId &&
                d.userId == local.userId && d.deviceId != local.deviceId) revocable.add(d.deviceId)
            devices.put(JSONObject().put("id",d.deviceId).put("name",d.displayName).put("fingerprint",d.fingerprint)
                .put("status",context.getString(if (device.active) R.string.status_active else R.string.status_revoked))
                .put("revoke",d.deviceId in revocable))
        }
        data.put("devices",devices).put("devicesTitle",context.getString(R.string.label_devices))
            .put("revoke",context.getString(R.string.action_revoke)).put("confirmRevoke",context.getString(R.string.confirm_revoke))
        if (native == null) data.put("guidance",context.getString(R.string.guidance_root_required))
    }
    if (native != null) {
        data.put("offline",native.offline).put("offlineLabel",context.getString(R.string.native_work_offline))
        native.path?.let { data.put("path",context.getString(if (it=="direct") R.string.native_path_direct else R.string.native_path_relay)) }
        if (canJoin) data.put("pasteLabel",context.getString(R.string.native_paste_invitation)).put("paste",pasted)
    }
    state.connectionError?.let { data.put("error",context.getString(errorCopy(it))) }
    data.put("transfers",JSONArray(state.transfers.values.map { t ->
        val label = when(t.status) {
            "failed" -> R.string.status_media_failed
            "verified" -> R.string.status_media_verified
            else -> R.string.status_media_pending
        }
        JSONObject().put("status",context.getString(label)).put("fraction",if (t.total > 0) t.done.toDouble()/t.total else 0.0)
    })).put("failed",state.transfers.values.any { it.status=="failed" })
    return WorkspacePage(data) { cmd ->
        val value = cmd.optString("value")
        when(cmd.optString("action")) {
            "invite" -> if (canJoin) perform { repository.createPartnerInvitation() }
            "join" -> if (canJoin && value.isNotBlank()) perform {
                requireProtocol(if (native == null) value.length <= 64 else value.toByteArray().size <= 32768, "INVALID_INVITATION")
                repository.joinPartnerInvitation(value)
            }
            "verify" -> if (auth==null && code!=null && peer!=null && stage=="verifying" && cmd.optBoolean("verified") &&
                value==code && cmd.optString("fingerprint")==peer.fingerprint) perform { repository.confirmPartner(true) }
            "copy" -> if (invitation!=null && auth==null && value==invitation)
                clipboard?.setPrimaryClip(ClipData.newPlainText(context.getString(R.string.partner_code), invitation))
            "paste" -> if (canJoin && native!=null) clipboard?.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.text?.toString()?.let {
                pasted = JSONObject().put("id",uid()).put("value",it)
            }
            "cancelInvite" -> if (native!=null && auth==null && stage=="waiting" && value==invitation) perform { repository.cancelNativeInvitation() }
            "offline" -> if (native!=null && value==(!native.offline).toString()) perform { repository.nativeOffline(!native.offline) }
            "enroll" -> if (native==null && auth==null && local!=null) enroll()
            "revoke" -> if (value in revocable && cmd.optString("fingerprint")==auth?.devices?.get(value)?.descriptor?.fingerprint)
                perform { repository.revoke(value) }
            "reconnect" -> if (state.connectionError!=null) repository.reconnect()
            "retryMedia" -> if (data.optBoolean("failed")) perform { repository.retryMedia() }
        }
    }
}
