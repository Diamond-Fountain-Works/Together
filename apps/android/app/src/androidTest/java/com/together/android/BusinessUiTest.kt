package com.together.android

import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.contract.ActivityResultContract
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.core.app.ActivityOptionsCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.together.android.ui.TogetherApp
import com.together.domain.*
import com.together.protocol.*
import java.io.File
import java.time.Instant
import kotlinx.coroutines.*
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class BusinessUiTest {
    @get:Rule val compose = createAndroidComposeRule<com.together.android.qa.BusinessQaActivity>()
    @get:Rule val testName = org.junit.rules.TestName()
    private lateinit var space: BusinessTestSpace
    private val instrumentation
        get() = InstrumentationRegistry.getInstrumentation()

    @Before
    fun setup() = runBlocking {
        val base = InstrumentationRegistry.getArguments().getString("relayURL")
        Assume.assumeTrue("Local C1 UI NOT RUN without explicit URL", base != null)
        space = BusinessTestSpace(instrumentation.targetContext, base!!)
        space.start()
        if (
            testName.methodName ==
                "stalledProviderDoesNotBlockEditorDismissalOrLocalCommandsAndCancelsCleanly"
        ) {
            // Inject only the system picker result. The real editor callback, provider I/O and
            // dismissal-owned coroutine run unchanged; native SAF itself has separate runtime QA.
            val registry =
                object : ActivityResultRegistry() {
                    override fun <I, O> onLaunch(
                        requestCode: Int,
                        contract: ActivityResultContract<I, O>,
                        input: I,
                        options: ActivityOptionsCompat?,
                    ) {
                        check(
                            contract
                                is
                                androidx.activity.result.contract.ActivityResultContracts.OpenDocument
                        )
                        val uri =
                            android.net.Uri.parse(
                                "content://${instrumentation.context.packageName}.stalled-media/synthetic.png"
                            )
                        dispatchResult(
                            requestCode,
                            android.app.Activity.RESULT_OK,
                            android.content.Intent().setData(uri),
                        )
                    }
                }
            val owner =
                object : ActivityResultRegistryOwner {
                    override val activityResultRegistry = registry
                }
            compose.setContent {
                CompositionLocalProvider(LocalActivityResultRegistryOwner provides owner) {
                    TogetherApp(space.repo)
                }
            }
        } else compose.setContent { TogetherApp(space.repo) }
    }

    @After
    fun close() {
        if (::space.isInitialized) space.close()
    }

    private fun text(id: Int) = instrumentation.targetContext.getString(id)

    private fun navigate(page: String) = WebControls.tap("nav.$page")

    private fun waitFor(condition: () -> Boolean) {
        try {
            compose.waitUntil(20000, condition)
        } catch (e: Throwable) {
            val state = space.repo.state.value
            android.util.Log.e(
                "TogetherPhysicalQa",
                "UI wait failed: loaded=${state.loaded}, ready=${state.historyReady}, writable=${state.canWrite}, connection=${state.connection}, error=${state.error}, connectionError=${state.connectionError}, tasks=${state.snapshot.of("task").size}",
            )
            android.util.Log.e(
                "TogetherPhysicalQa",
                runCatching { compose.onRoot(useUnmergedTree = true).printToString() }
                    .getOrDefault("No Compose root available"),
            )
            throw e
        }
    }

    private fun capture(name: String) {
        compose.waitForIdle()
        if (name != "gift-audio-editor" && name != "gift-opened") {
            if (name == "tasks-completed") WebControls.check("//body[not(.//*[@data-glass-moving])]")
            WebControls.awaitPaint()
        }
        instrumentation.uiAutomation.waitForIdle(250, 5000)
        require(Regex("[a-z0-9-]+").matches(name))
        val prefix =
            InstrumentationRegistry.getArguments().getString("capturePrefix") ?: "phone-light"
        require(Regex("[a-z0-9-]+").matches(prefix))
        fun shell(command: String) {
            val p = instrumentation.uiAutomation.executeShellCommand(command)
            android.os.ParcelFileDescriptor.AutoCloseInputStream(p).use { it.readBytes() }
        }
        val directory =
            InstrumentationRegistry.getArguments().getString("captureDirectory")
                ?: "together-phase-b-candidates"
        require(Regex("together-[a-z0-9-]+").matches(directory))
        shell("mkdir -p /data/local/tmp/$directory")
        shell("screencap -p /data/local/tmp/$directory/$prefix-$name.png")
    }

    @Test
    fun stalledProviderDoesNotBlockEditorDismissalOrLocalCommandsAndCancelsCleanly() = runBlocking {
        val resolver = instrumentation.targetContext.contentResolver
        val authority = instrumentation.context.packageName + ".stalled-media"
        val status = android.net.Uri.parse("content://$authority/status")
        val release = android.net.Uri.parse("content://$authority/release")
        WebControls.tap("app.actions")
        WebControls.tap("menu.gift")
        compose.onNodeWithText(text(R.string.action_add_photo)).performScrollTo().performClick()
        try {
            waitFor {
                resolver.query(status, null, null, null, null)?.use {
                    it.moveToFirst() && it.getInt(0) == 1
                } == true
            }
            withTimeout(3000) {
                space.repo.saveDraft(GiftDraft("Synthetic draft remains editable"))
            }
            compose.onNodeWithTag("media.importing").assertExists()
            compose.onNodeWithTag("sheet.close").performClick()
            compose.waitUntil(3000) {
                compose.onAllNodesWithTag("gift.editor").fetchSemanticsNodes().isEmpty()
            }
            compose.onNodeWithTag("gift.editor").assertDoesNotExist()
            withTimeout(3000) {
                space.repo.execute { task(null, "Synthetic concurrent edit", "", null, null, null) }
            }
            assertTrue(
                space.repo.state.value.snapshot.of("task").any {
                    it.fields.text("title") == "Synthetic concurrent edit"
                }
            )
            waitFor { space.repo.mediaFiles.root.listFiles().orEmpty().isEmpty() }
            assertTrue(space.repo.state.value.staged.isEmpty())
        } finally {
            // Bounded escape even if a platform fails to interrupt a provider read.
            resolver.delete(release, null, null)
        }
    }

    @Test
    fun recordPauseResumePreviewAndAudioOnlyGiftUsesOneQuota() {
        if (android.os.Build.HARDWARE in setOf("ranchu", "goldfish")) {
            val permission =
                instrumentation.uiAutomation.executeShellCommand(
                    "pm grant com.together.android.debug android.permission.RECORD_AUDIO"
                )
            android.os.ParcelFileDescriptor.AutoCloseInputStream(permission).use { it.readBytes() }
        }
        WebControls.tap("app.actions")
        WebControls.tap("menu.gift")
        compose.onNodeWithText(text(R.string.action_record_audio)).performScrollTo().performClick()
        // A native permission window temporarily owns all semantics. Wait on the actual OS
        // permission before querying Compose; do not click/grant a physical permission in code.
        if (android.os.Build.HARDWARE !in setOf("ranchu", "goldfish")) {
            val deadline = android.os.SystemClock.elapsedRealtime() + 60000
            while (
                instrumentation.targetContext.checkSelfPermission(
                    android.Manifest.permission.RECORD_AUDIO
                ) != android.content.pm.PackageManager.PERMISSION_GRANTED &&
                    android.os.SystemClock.elapsedRealtime() < deadline
            ) Thread.sleep(100)
            Assume.assumeTrue(
                "Physical microphone permission was not manually granted; recording NOT RUN",
                instrumentation.targetContext.checkSelfPermission(
                    android.Manifest.permission.RECORD_AUDIO
                ) == android.content.pm.PackageManager.PERMISSION_GRANTED,
            )
        }
        compose.waitUntil(10000) {
            compose
                .onAllNodesWithText(text(R.string.action_stop_recording))
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        Thread.sleep(1200)
        compose.onNodeWithText(text(R.string.action_pause)).performClick()
        Thread.sleep(250)
        compose.onNodeWithText(text(R.string.action_resume)).performClick()
        Thread.sleep(800)
        compose.onNodeWithText(text(R.string.action_stop_recording)).performClick()
        waitFor { space.repo.state.value.draft.audioAssetId != null }
        compose.onNodeWithTag("audio.play").performScrollTo().assertIsEnabled()
        compose.onNodeWithTag("audio.play").performClick()
        compose.waitUntil(8000) {
            compose
                .onAllNodes(
                    hasText("0:01 /", substring = true) or hasText("0:02 /", substring = true)
                )
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        compose.onNodeWithText(text(R.string.action_pause)).performClick()
        compose.onNodeWithText(text(R.string.action_play)).assertIsDisplayed()
        capture("gift-audio-editor")
        compose.onNodeWithTag("sheet.save").performClick()
        waitFor {
            space.repo.state.value.snapshot.gifts.values.any {
                it.entity.fields.id("senderId") == space.repo.state.value.descriptor?.userId
            }
        }
        val gift =
            space.repo.state.value.snapshot.gifts.values.single {
                it.entity.fields.id("senderId") == space.repo.state.value.descriptor?.userId
            }
        assertNull(gift.entity.fields.id("photoAssetId"))
        assertTrue(gift.entity.fields.text("textContent").isNullOrBlank())
        val audio =
            Asset.from(
                space.repo.state.value.snapshot.entities.getValue(
                    gift.entity.fields.id("audioAssetId")!!
                )
            )
        assertEquals("m4a", audio.fileExtension)
        assertTrue(space.repo.mediaFiles.verified(audio))
        waitFor { gift.id in space.repo.state.value.giftSynced }
        compose.onNodeWithTag("gift.editor").assertDoesNotExist()
    }

    @Test
    fun taskEditorFlexibleLaterEditCompleteReopenAndTombstone() {
        navigate("plans")
        compose.openSheet("task.new", "task.editor")
        WebControls.input("task.title","Synthetic UI flexible")
        androidx.test.espresso.Espresso.closeSoftKeyboard()
        compose.waitForIdle()
        WebControls.click("//*[contains(@class,'recurrence')]//*[@role='combobox']")
        WebControls.click("(//*[@role='option'])[3]")
        WebControls.check("//*[@id='task.save' and not(//*[@role='option'])]")
        capture("task-editor")
        WebControls.tap("task.save")
        waitFor { space.repo.state.value.snapshot.of("task").size == 1 }
        val id = space.repo.state.value.snapshot.of("task").single().id
        WebControls.expect("task.toggle.$id")
        capture("tasks-pending")
        WebControls.tap("task.toggle.$id")
        compose.awaitSheet("task.next")
        WebControls.tap("next.save")
        waitFor {
            space.repo.state.value.snapshot.entities[id]?.fields?.text("status") == "completed"
        }
        assertEquals(1, space.repo.state.value.snapshot.of("task").size)
        WebControls.tab("plans.taskFilter",2)
        WebControls.check("//*[@id='task.open.$id']//s[text()='Synthetic UI flexible']")
        capture("tasks-completed")
        compose.openSheet("task.open.$id", "task.editor")
        WebControls.input("task.title","Synthetic UI edited")
        WebControls.tap("task.save")
        waitFor {
            space.repo.state.value.snapshot.entities[id]?.fields?.text("title") ==
                "Synthetic UI edited"
        }
        WebControls.tap("task.toggle.$id")
        WebControls.tab("plans.taskFilter",1)
        WebControls.check("//*[@id='task.open.$id' and not(.//s)]")
        WebControls.deleteTask(id)
        waitFor { space.repo.state.value.snapshot.entities[id]?.deletedAt != null }
        WebControls.check("//div[@role='status']")
    }

    @Test
    fun actualFinanceCRUDCurrencyBillsAndReviewUseOneLedger() {
        WebControls.expect("home.pending")
        capture("home-populated")
        navigate("finances")
        WebControls.expect("finance.new")
        capture("reserves-empty")
        compose.openSheet("finance.new", "finance.editor")
        WebControls.input("finance.amount.original","100.01")
        WebControls.tap("finance.save")
        waitFor { space.repo.state.value.snapshot.of("reserveEntry").size == 1 }
        WebControls.check("//*[starts-with(@id,'finance.record.')]")
        capture("reserves-populated")
        WebControls.tab("finance.tabs",2)
        compose.openSheet("finance.new", "finance.editor")
        WebControls.input("finance.expense.title","Synthetic UI AA")
        WebControls.input("finance.amount.original","9.99")
        WebControls.click("//*[contains(@class,'select-payment')]//*[@role='combobox']")
        WebControls.click("//*[@role='option' and contains(.,'${text(R.string.payment_aa)}')]")
        WebControls.check("//*[@id='finance.save' and not(//*[@role='option'])]")
        capture("expense-aa-editor")
        WebControls.tap("finance.save")
        waitFor { space.repo.state.value.snapshot.of("expense").size == 1 }
        assertEquals(
            999,
            FinanceProjection.statistics(space.repo.state.value.snapshot).personal.values.sum(),
        )
        compose.openSheet("finance.new", "finance.editor")
        WebControls.tap("finance.currency.open")
        WebControls.expect("finance.currency.search")
        capture("currency-wheel")
        WebControls.input("finance.currency.search","JPY")
        WebControls.tap("finance.currency.JPY")
        WebControls.check("//*[@id='finance.amount.original' and @value='' and not(//*[@role='dialog'])]")
        WebControls.input("finance.expense.title","Synthetic JPY expense")
        WebControls.input("finance.amount.original","1000")
        WebControls.input("finance.amount.cny","48.26")
        WebControls.tap("finance.save")
        waitFor { space.repo.state.value.snapshot.of("expense").size == 2 }
        WebControls.tab("finance.tabs",3)
        compose.openSheet("finance.new", "finance.editor")
        WebControls.input("finance.bill.title","Synthetic UI bill")
        WebControls.input("finance.amount.original","68")
        WebControls.click("//*[contains(@class,'select-day')]//*[@role='combobox']")
        WebControls.click("//*[@role='option' and normalize-space(.)='31']")
        WebControls.check("//*[@id='finance.save' and not(//*[@role='option'])]")
        capture("bill-editor")
        WebControls.tap("finance.save")
        waitFor { space.repo.state.value.snapshot.of("recurringBill").size == 1 }
        WebControls.check("//*[starts-with(@id,'finance.record.')]")
        capture("bills-populated")
        runBlocking {
            space.now = Instant.parse("2026-10-31T04:00:00Z")
            space.repo.execute { emptyList() }
        }
        waitFor {
            space.repo.state.value.snapshot.of("expense").any { it.fields.id("billId") != null }
        }
        val billExpense =
            space.repo.state.value.snapshot.of("expense").single { it.fields.id("billId") != null }
        val before = FinanceProjection.statistics(space.repo.state.value.snapshot).bookBalance
        WebControls.tab("finance.tabs",2)
        compose.openSheet("finance.record.${billExpense.id}", "finance.editor")
        WebControls.tap("expense.confirm")
        waitFor {
            space.repo.state.value.snapshot.entities[billExpense.id]?.fields?.text("status") ==
                "reconciled"
        }
        assertEquals(
            before,
            FinanceProjection.statistics(space.repo.state.value.snapshot).bookBalance,
        )
        WebControls.tap("app.actions")
        compose.openSheet("finance.settings", "finance.editor")
        WebControls.expect("finance.card.new")
        capture("cycle-settings")
        WebControls.tap("sheet.cancel")
        navigate("plans")
        WebControls.check("//*[@id='plans.taskFilter' and count(.//*[@role='radio'])=2 and (.//*[@role='radio'])[1]/@aria-checked='true']")
        WebControls.expect("task.new")
        WebControls.tab("plans.taskFilter",2)
        WebControls.check("//*[@id='plans.taskFilter' and (.//*[@role='radio'])[2]/@aria-checked='true' and not(//*[@id='task.new'])]")
        if (instrumentation.targetContext.resources.configuration.screenWidthDp <= 480) WebControls.tap("app.actions")
        navigate("settings")
        WebControls.expect("profile.open")
        capture("settings")
        navigate("connection")
        WebControls.expect("connection.state")
        capture("connection")
    }

    @Test
    fun wishesBeneficiaryConfirmsAndHistoryDoesNotRequireFinancialApproval() {
        val grant = runBlocking { space.grantToMe() }
        navigate("wishes")
        WebControls.expect("wish.grant.open.$grant")
        capture("wishes-populated")
        compose.openSheet("wish.grant.open.$grant", "wish.detail")
        compose.openSheet("wish.new", "wish.wish")
        WebControls.input("wish.title","Synthetic UI wish")
        WebControls.tap("wish.save")
        waitFor { space.repo.state.value.snapshot.wishes.size == 1 }
        val wish = space.repo.state.value.snapshot.wishes.values.single()
        space.writeRemote { listOf(wishAction(wish.id, "requestFulfillment")) }
        waitFor { space.repo.state.value.snapshot.wishes[wish.id]?.status == "completionRequested" }
        WebControls.expect("wish.confirm.${wish.id}")
        capture("wish-fulfillment")
        WebControls.tap("wish.confirm.${wish.id}")
        waitFor { space.repo.state.value.snapshot.wishes[wish.id]?.status == "fulfilled" }
        assertEquals(2, space.repo.state.value.snapshot.remaining(grant))
        WebControls.tap("wish.grant.detail.close")
        WebControls.tap("app.actions")
        compose.openSheet("menu.changes", "changes.sheet")
        WebControls.expect("changes.close")
        capture("change-review")
        WebControls.tap("changes.close")
    }

    @Test
    fun sealedGiftHasNoPrivateSemanticsUntilOpenAndContentReceiptIsIndependent() {
        space.repo.noteInteraction()
        val id = runBlocking { space.receivedGift() }
        compose.onNodeWithTag("gift.reveal").assertDoesNotExist()
        WebControls.expect("gift.unread")
        capture("home-unread-gift")
        WebControls.tap("app.actions")
        compose.openSheet("menu.gifts", "gift.history")
        compose.openSheet("gift.history.open.$id", "gift.reveal")
        compose.onNodeWithTag("gift.privateText").assertDoesNotExist()
        compose.onNodeWithText("Synthetic private gift sentinel").assertDoesNotExist()
        WebControls.check("//*[@id='gift.open' and .//*[@role='slider'] and not(//*[contains(text(),'Synthetic private gift sentinel')])]")
        capture("gift-sealed")
        WebControls.slideToOpen()
        waitFor { space.repo.state.value.presentations[id]?.openedAt != null }
        compose.onNodeWithTag("gift.privateText").performScrollTo().assertIsDisplayed()
        capture("gift-opened")
        compose.onNodeWithTag("audio.play").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText(text(R.string.action_play)).assertIsDisplayed()
        compose.onNodeWithTag("audio.play").performClick()
        compose.waitUntil(8000) {
            compose
                .onAllNodes(
                    hasText("0:01 / 0:03") or hasText("0:02 / 0:03") or hasText("0:03 / 0:03")
                )
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        compose.onNodeWithText(text(R.string.action_pause)).performClick()
        compose.onNodeWithText(text(R.string.action_play)).assertIsDisplayed()
        compose.onNodeWithTag("gift.savePhoto").performScrollTo().assertIsDisplayed()
        space.writeRemote {
            listOf(
                record(
                    actor,
                    "profile",
                    mapOf("relationshipLabel" to LogValue.string("future family")),
                    false,
                )
            )
        }
        waitFor {
            space.repo.state.value.snapshot.entities[space.fixture.b.descriptor.userId]
                ?.fields
                ?.text("relationshipLabel") == "future family"
        }
        compose
            .onNodeWithText(text(R.string.gift_title_unknown_text))
            .performScrollTo()
            .assertIsDisplayed()
        compose.onNodeWithTag("gift.received").performClick()
        compose.onNodeWithTag("gift.reveal").assertDoesNotExist()
        runBlocking { space.repo.presentedGift(id, true) }
        val state = space.repo.state.value.presentations[id]!!
        assertTrue(state.hasAutoPresented)
        assertNotNull(state.openedAt)
        val gift = space.repo.state.value.snapshot.gifts.getValue(id)
        val photo =
            Asset.from(
                space.repo.state.value.snapshot.entities.getValue(
                    gift.entity.fields.id("photoAssetId")!!
                )
            )
        val export = File(space.context.cacheDir, "synthetic-export-${space.namespace}.png")
        space.repo.mediaFiles.export(photo, export.outputStream())
        assertEquals(photo.sha256, MediaFiles.digest(export))
    }
}
