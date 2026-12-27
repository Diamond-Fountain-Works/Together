package com.together.android

import android.os.SystemClock
import android.webkit.WebView
import android.os.ParcelFileDescriptor
import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONArray
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.assertIsDisplayed
import androidx.test.espresso.Espresso.onView
import androidx.test.espresso.matcher.ViewMatchers.isAssignableFrom
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import androidx.test.espresso.web.sugar.Web.onWebView
import androidx.test.espresso.web.webdriver.DriverAtoms.*
import androidx.test.espresso.web.webdriver.Locator
import androidx.test.espresso.web.assertion.WebViewAssertions.webMatches
import org.hamcrest.Matchers.containsString

/** Only the isolated debug Activity. Wait for a rendered control before dispatching a single action. */
internal object WebControls {
    private fun query(selector: String) = onWebView().withElement(findElement(Locator.XPATH, selector))
    private fun find(selector: String) {
        val until = SystemClock.elapsedRealtime() + 10000
        while (true) {
            try {
                query(selector).perform(webScrollIntoView())
                return
            } catch (failure: RuntimeException) {
                if (SystemClock.elapsedRealtime() >= until) throw failure
                SystemClock.sleep(80)
            }
        }
    }
    // DOM queries can succeed while Android still displays the previous frame.
    fun awaitPaint() {
        val painted = CountDownLatch(1)
        onView(isAssignableFrom(WebView::class.java)).check { view, missing ->
            if (missing != null) throw missing
            val web = view as WebView
            web.postVisualStateCallback(0, object : WebView.VisualStateCallback() {
                override fun onComplete(requestId: Long) {
                    web.postOnAnimation { web.postOnAnimation { painted.countDown() } }
                }
            })
        }
        kotlin.check(painted.await(8, TimeUnit.SECONDS)) { "WebView did not paint the requested page" }
    }
    fun slideToOpen() {
        val measured = CountDownLatch(1)
        lateinit var gesture: String
        onView(isAssignableFrom(WebView::class.java)).check { view, missing ->
            if (missing != null) throw missing
            val web = view as WebView
            val origin = IntArray(2)
            web.getLocationOnScreen(origin)
            web.evaluateJavascript("""
                (() => {
                    const r = document.querySelector('[role=slider]').getBoundingClientRect()
                    return [r.left+r.height/2, r.right-r.height/2, r.top+r.height/2, innerWidth]
                })()
            """.trimIndent()) { result ->
                val rect = JSONArray(result)
                val scale = web.width / rect.getDouble(3)
                fun x(index: Int) = origin[0] + (rect.getDouble(index) * scale).toInt()
                val y = origin[1] + (rect.getDouble(2) * scale).toInt()
                gesture = "input swipe ${x(0)} $y ${x(1)} $y 600"
                measured.countDown()
            }
        }
        kotlin.check(measured.await(8, TimeUnit.SECONDS))
        val input = InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand(gesture)
        ParcelFileDescriptor.AutoCloseInputStream(input).use { it.readBytes() }
    }
    fun expect(id: String) = find("//*[@id='$id']")
    fun check(xpath: String) = find(xpath)
    fun contains(id: String, text: String) {
        expect(id)
        query("//*[@id='$id']").check(webMatches(getText(), containsString(text)))
    }
    fun click(xpath: String) {
        find(xpath)
        query(xpath).perform(webClick())
    }
    fun tap(id: String) = click("//*[@id='$id']")
    fun input(id: String, text: String) {
        expect(id)
        query("//*[@id='$id']").perform(clearElement()).perform(webKeys(text))
    }
    fun tab(group: String, index: Int) = click("(//*[@id='$group']//*[@role='radio'])[$index]")
    fun deleteTask(id: String) {
        click("//*[@id='$id']//button[contains(@class,'options')]")
        tap("task.delete.$id")
        click("(//*[@role='alertdialog']//button)[last()]")
    }
}


// A Compose dialog owns another window. Bind the next Espresso query only
// after the correct window is visible, without replaying the opening action.
internal fun ComposeTestRule.openSheet(id: String, tag: String) {
    WebControls.tap(id)
    awaitSheet(tag)
}

internal fun ComposeTestRule.awaitSheet(tag: String) {
    waitUntil(10000) { onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() }
    onNodeWithTag(tag).assertIsDisplayed()
}
