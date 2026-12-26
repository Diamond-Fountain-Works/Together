package com.together.android

import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import com.together.android.data.TogetherRepository
import com.together.android.ui.TogetherWebView
import com.together.android.ui.connectionPage
import com.together.protocol.PartnerPairingState
import com.together.protocol.uid
import kotlinx.coroutines.*
import org.json.JSONObject
import org.junit.*
import org.junit.Assert.*

/** Render real connection controls and intercept the boundary before any network operation. */
class PartnerPairingUiTest {
    @get:Rule val compose = createAndroidComposeRule<com.together.android.qa.BusinessQaActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private lateinit var repo: TogetherRepository
    private val commands = mutableListOf<JSONObject>()

    private fun show(pair: PartnerPairingState) {
        repo = TogetherRepository(InstrumentationRegistry.getInstrumentation().targetContext,scope,uid())
        compose.setContent {
            val snapshot = TogetherRepository.State(partnerPairing = pair)
            val screen = connectionPage(snapshot,repo,{},{})
            TogetherWebView(screen.content) { commands.add(JSONObject(it)) }
        }
    }
    @After fun close() {
        if (::repo.isInitialized) runBlocking { repo.close() }
        scope.cancel()
    }
    @Test fun partnerCodeIsTypedAndJoinUsesThatText() {
        show(PartnerPairingState())
        WebControls.tap("partner.create")
        compose.waitUntil(5000) { commands.size == 1 }
        assertEquals("invite",commands.single().getString("action"))
        WebControls.check("//*[@id='partner.join' and @disabled]")
        WebControls.input("partner.codeInput","ABCD23456789")
        WebControls.tap("partner.join")
        compose.waitUntil(5000) { commands.size == 2 }
        assertEquals("join",commands.last().getString("action"))
        assertEquals("ABCD23456789",commands.last().getString("value"))
    }
    @Test fun unavailableServiceIsAnErrorAndNotASuccessfulPairing() {
        show(PartnerPairingState("error",error="PARTNER_SERVICE_UPGRADE_REQUIRED"))
        WebControls.check("//*[@id='partner.error' and not(//*[@id='pairing.confirm'])]")
        WebControls.expect("partner.codeInput")
        assertTrue(commands.isEmpty())
    }
}
