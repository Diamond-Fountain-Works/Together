package com.together.android

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.together.android.data.TogetherRepository
import com.together.android.ui.TogetherApp
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Runs only on the independent com.together.android.debug installation. The text below is a test
 * fixture, never bundled as live product content.
 */
@RunWith(AndroidJUnit4::class)
class FoundationUiTest {
    @get:Rule val compose = createAndroidComposeRule<com.together.android.qa.BusinessQaActivity>()

    @Test
    fun offlineTaskCreateEditCompleteDeleteAndCloseSheets() {
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        val repository =
            TogetherRepository(
                InstrumentationRegistry.getInstrumentation().targetContext,
                scope,
                com.together.protocol.uid(),
            )
        try {
            runBlocking { withTimeout(15000) { repository.state.first { it.loaded } } }
            compose.setContent { TogetherApp(repository) }
            val title = "Synthetic Android QA " + com.together.protocol.uid()
            val edited = title + " edited"
            val context = InstrumentationRegistry.getInstrumentation().targetContext
            if (context.resources.configuration.screenHeightDp > 480) {
                WebControls.contains("nav.plans", context.getString(R.string.nav_plans))
            }
            WebControls.tap("nav.plans")
            compose.openSheet("task.new", "task.editor")
            WebControls.input("task.title",title)
            WebControls.input("task.notes","Synthetic offline notes")
            WebControls.tap("task.save")
            WebControls.click("//strong[text()='$title']")
            compose.awaitSheet("task.editor")
            WebControls.input("task.title",edited)
            WebControls.tap("task.save")
            WebControls.check("//strong[text()='$edited']")
            val id =
                repository.state.value.snapshot
                    .of("task")
                    .single {
                        it.deletedAt == null &&
                            com.together.protocol.LogValue.string(it.fields["title"]) == edited
                    }
                    .id
            WebControls.tap("task.toggle.$id")
            WebControls.tab("plans.taskFilter",2)
            WebControls.check("//*[@id='task.open.$id']//s[text()='$edited']")
            WebControls.deleteTask(id)
            compose.waitUntil(15000) { repository.state.value.snapshot.entities[id]?.deletedAt != null }
            WebControls.check("//div[@role='status' and not(//*[@id='task.open.$id'])]")
            WebControls.tap("nav.home")
            WebControls.tap("app.actions")
            compose.openSheet("menu.changes", "changes.sheet")
            WebControls.tap("changes.close")
            WebControls.tap("nav.connection")
            WebControls.tap("device.add")
            compose.onNodeWithTag("device.importOffer").assertIsDisplayed()
            compose.onNodeWithText(compose.activity.getString(R.string.action_close)).performClick()
        } finally {
            runBlocking { repository.close() }
            scope.cancel()
        }
    }
}
