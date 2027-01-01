package org.gahshomar.app

import android.app.LocaleManager
import android.content.Context
import android.os.Build
import android.os.LocaleList
import android.text.TextUtils
import android.view.View
import org.gahshomar.core.Lang
import org.gahshomar.shared.Store
import org.gahshomar.shared.withLang

/**
 * The language in the app's settings and the one in Android's own App languages screen
 * (Android 13 and later) are one choice. The store keeps it, since widgets, the tile and the
 * watch read it there; Android gets a copy. Older versions have no such screen: nothing happens.
 */
object AppLanguage {
    /**
     * Takes over a language chosen in App languages, with all that choosing it in the app changes.
     * With none chosen there ("System default", or before the first start) the app's own choice
     * is written there instead: the user's choice is kept, and both places show it.
     */
    fun fromSystem(context: Context, store: Store = Store.get(context)) {
        if (Build.VERSION.SDK_INT < 33) return
        // Never a reason not to start: the setting in the app works without the system's copy.
        runCatching {
            val lm = context.getSystemService(LocaleManager::class.java) ?: return
            val stored = store.prefs
            val chosen = chosen(lm)
            if (chosen == null) write(lm, stored.lang)
            // The store's listeners then find both the same, so this does not come back.
            else if (chosen != stored.lang) store.prefs = stored.withLang(chosen)
        }
    }

    /** Shows the app's language in App languages, after a change in the app. */
    fun toSystem(context: Context, store: Store = Store.get(context)) {
        if (Build.VERSION.SDK_INT < 33) return
        runCatching {
            val lm = context.getSystemService(LocaleManager::class.java) ?: return
            val lang = store.prefs.lang
            // Only a real change: writing starts the open activity again.
            if (chosen(lm) != lang) write(lm, lang)
        }
    }

    /**
     * Whether the phone itself reads right to left: its launcher lays the widgets out that way,
     * whatever the app's language. The app's own resources do not tell: from Android 13 they are
     * in the language written to App languages above, so they always agree with the app.
     */
    fun phoneRtl(context: Context): Boolean {
        val phone = if (Build.VERSION.SDK_INT >= 33) runCatching { context.getSystemService(LocaleManager::class.java)?.systemLocales?.takeUnless { it.isEmpty }?.get(0) }.getOrNull() else null
        // Before Android 13 an app has no language of its own, and its resources are the phone's.
        return if (phone != null) TextUtils.getLayoutDirectionFromLocale(phone) == View.LAYOUT_DIRECTION_RTL
        else context.applicationContext.resources.configuration.layoutDirection == View.LAYOUT_DIRECTION_RTL
    }

    /** The system's choice for this app; null without one, or with a language the app does not have. */
    private fun chosen(lm: LocaleManager): Lang? {
        val list = lm.applicationLocales
        for (i in 0 until list.size()) when (list[i].language) {
            "fa" -> return Lang.FA
            "en" -> return Lang.EN
        }
        return null
    }

    private fun write(lm: LocaleManager, lang: Lang) {
        lm.applicationLocales = LocaleList.forLanguageTags(if (lang == Lang.FA) "fa" else "en")
    }
}
