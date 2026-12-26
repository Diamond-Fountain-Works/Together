package com.together.android

import android.content.ContextWrapper
import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.together.android.data.TogetherRepository
import com.together.android.localization.AppLanguage
import com.together.android.ui.TogetherApp
import com.together.protocol.uid
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Isolated QA Activity and synthetic namespace; never opens the installed user workspace. */
@RunWith(AndroidJUnit4::class)
class LanguageNavigationUiTest {
    @get:Rule val compose = createAndroidComposeRule<com.together.android.qa.BusinessQaActivity>()

    @Test fun languageIsASettingsGlobeAndOptionsAppearOnlyOnClick() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        check(context.packageName == "com.together.android.debug")
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        val repository = TogetherRepository(context, scope, uid())
        try {
            runBlocking { withTimeout(15000) { repository.state.first { it.loaded } } }
            compose.setContent {
                var language by remember { mutableStateOf(AppLanguage.ENGLISH) }
                val localized = remember(language) {
                    val configuration = Configuration(context.resources.configuration)
                    configuration.setLocales(LocaleList(language.locale))
                    val localizedResources = context.createConfigurationContext(configuration).resources
                    object : ContextWrapper(compose.activity) {
                        override fun getResources() = localizedResources
                    }
                }
                CompositionLocalProvider(LocalContext provides localized,
                    LocalConfiguration provides localized.resources.configuration,
                    LocalResources provides localized.resources) {
                    TogetherApp(repository, language, { language = it })
                }
            }
            WebControls.check("//*[@id='nav.settings' and not(//*[@id='settings.language']) and not(//*[text()='Language'])]")
            WebControls.tap("nav.settings")
            WebControls.check("//*[@id='settings.language' and not(//*[@id='language.zh-CN']) and not(//*[text()='Language'])]")
            WebControls.tap("settings.language")
            WebControls.tap("language.zh-CN")
            WebControls.check("//h2[text()='设置' and not(//*[@id='language.zh-CN'])]")
            WebControls.contains("profile.open","资料")
            compose.openSheet("profile.open", "profile.editor")
            WebControls.contains("sheet.cancel","取消")
            WebControls.tap("sheet.cancel")
            WebControls.tap("settings.language")
            WebControls.contains("language.zh-CN","中文")
            WebControls.contains("language.en","英语")
            val screenshot = InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot()
            java.io.File(context.cacheDir, "language-settings-zh-menu.png").outputStream().use {
                screenshot.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
            }
            WebControls.tap("language.en")
            WebControls.check("//h2[text()='Settings']")
        } finally {
            runBlocking { repository.close() }
            scope.cancel()
        }
    }
}
