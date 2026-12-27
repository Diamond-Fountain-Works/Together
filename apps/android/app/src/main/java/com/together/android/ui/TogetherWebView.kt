package com.together.android.ui

import android.annotation.SuppressLint
import android.content.Context
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.viewinterop.AndroidView
import org.json.JSONObject

/** Only the packaged React document can communicate with this view. */
@SuppressLint("SetJavaScriptEnabled")
private class WorkspaceView(
    context: Context,
) : WebView(context) {
    private lateinit var language: String
    private var checkpoint: String? = null
    // Bundle bytes are immutable for the application process. Never cache a user screen here.
    private companion object {
        private var document: String? = null
    }

    private var terminated = false
    private var ready = false
    @Volatile private var screen: String? = null
    var receive: ((String) -> Unit)? = null

    private inner class Bridge {
        @JavascriptInterface fun initial(): String =
            JSONObject().put("lang", language).put("screen", screen).put("checkpoint", checkpoint).toString()

        @JavascriptInterface fun postMessage(message: String) {
            post { receive?.invoke(message) }
        }
    }

    fun load(language: String, page: String?, checkpoint: String?, replace: () -> Unit) {
        this.language = language
        this.screen = page
        this.checkpoint = checkpoint
        // AndroidView can measure a WRAP_CONTENT WebView at full size while
        // Chromium still uses zero for CSS viewport height and media queries.
        layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
        settings.apply {
            blockNetworkLoads = true
            allowContentAccess = false
            allowFileAccess = false
            javaScriptEnabled = true
        }
        webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true
            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                receive = null
                terminated = true
                replace()
                return true
            }
            override fun onPageFinished(view: WebView, url: String) {
                ready = true
                screen?.let(::publish)
            }
        }
        addJavascriptInterface(Bridge(), "TogetherAndroid")
        val html = document ?: context.assets.open("TogetherWelcome.html").bufferedReader().use { it.readText() }.also { document = it }
        loadDataWithBaseURL(null, html, "text/html", "utf-8", null)
    }

    fun display(page: String?) {
        if (terminated || page == screen) return
        screen = page
        if (ready && page != null) publish(page)
    }

    private fun publish(page: String) {
        evaluateJavascript("window.togetherUpdate(${JSONObject.quote(page)}, '$language')", null)
    }

    fun close() {
        receive = null
        if (!terminated) removeJavascriptInterface("TogetherAndroid")
        destroy()
    }
}

@Composable
internal fun workspaceLanguage() = if (LocalConfiguration.current.locales[0].language == "zh") "zh-Hans" else "en"

@Composable
internal fun TogetherWebView(page: JSONObject? = null, language: String = workspaceLanguage(), receive: (String) -> Unit) {
    val screen = page?.toString()
    val generation = remember { mutableIntStateOf(0) }
    val kind = page?.optString("kind")
    val token = page?.optString("token")
    val recovery = remember(kind, token) { EditorRecovery() }
    key(language, page != null, generation.intValue) {
        AndroidView(
            modifier = Modifier.fillMaxSize(),
            factory = { context ->
                WorkspaceView(context).also { view ->
                    view.load(language, screen, recovery.checkpoint) { generation.intValue++ }
                }
            },
            update = { view ->
                view.receive = { raw ->
                    if (kind == "editor" || kind == "financeEditor") {
                        val command = runCatching { JSONObject(raw) }.getOrNull()
                        if (command?.optString("action") == "draft") {
                            if (command.optString("token") == token) {
                                val saved = command.optString("value")
                                val draft = runCatching { JSONObject(saved) }.getOrNull()
                                if (draft != null && draft.optString("token") == token && draft.optString("kind") == kind) {
                                    recovery.checkpoint = saved
                                    if (kind == "editor") receive(raw)
                                }
                            }
                        } else receive(raw)
                    } else receive(raw)
                }
                view.display(screen)
            },
            onRelease = { it.close() },
        )
    }
}

private class EditorRecovery { var checkpoint: String? = null }

internal class WorkspacePage(val content: JSONObject, val receive: (JSONObject) -> Unit = {})
