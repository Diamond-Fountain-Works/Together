package com.together.android.ui

import android.annotation.SuppressLint
import android.content.Context
import android.view.ViewGroup
import android.webkit.JavascriptInterface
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
private class WorkspaceView(context: Context, private val language: String, page: String?) : WebView(context) {
    private var ready = false
    @Volatile private var screen = page
    var receive: ((String) -> Unit)? = null

    private inner class Bridge {
        @JavascriptInterface fun initial(): String =
            JSONObject().put("lang", language).put("screen", screen).toString()

        @JavascriptInterface fun postMessage(message: String) {
            post { receive?.invoke(message) }
        }
    }

    init {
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
            override fun onPageFinished(view: WebView, url: String) {
                ready = true
                screen?.let(::publish)
            }
        }
        addJavascriptInterface(Bridge(), "TogetherAndroid")
        val html = context.assets.open("TogetherWelcome.html").bufferedReader().use { it.readText() }
        loadDataWithBaseURL(null, html, "text/html", "utf-8", null)
    }

    fun display(page: String?) {
        if (page == screen) return
        screen = page
        if (ready && page != null) publish(page)
    }

    private fun publish(page: String) {
        evaluateJavascript("window.togetherUpdate(${JSONObject.quote(page)}, '$language')", null)
    }

    fun close() {
        receive = null
        removeJavascriptInterface("TogetherAndroid")
        destroy()
    }
}

@Composable
internal fun workspaceLanguage() = if (LocalConfiguration.current.locales[0].language == "zh") "zh-Hans" else "en"

@Composable
internal fun TogetherWebView(page: JSONObject? = null, language: String = workspaceLanguage(), receive: (String) -> Unit) {
    val screen = page?.toString()
    key(language, page != null) {
        AndroidView(
            modifier = Modifier.fillMaxSize(),
            factory = { WorkspaceView(it, language, screen) },
            update = { it.receive = receive; it.display(screen) },
            onRelease = { it.close() },
        )
    }
}

internal class WorkspacePage(val content: JSONObject, val receive: (JSONObject) -> Unit = {})
