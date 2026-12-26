package org.gahshomar.app

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.gahshomar.app.ui.AppState
import org.gahshomar.core.Lang
import org.gahshomar.shared.Prefs
import org.gahshomar.shared.Store
import org.gahshomar.shared.defaultWeek
import org.gahshomar.shared.mainCalendar
import org.gahshomar.core.MonthNames

/** The date every test runs on (as in the web app's tests). */
const val TODAY = "2026-12-18"

/** The web app's test events (web/e2e/app.spec.ts). */
const val SAMPLES = """[{"id":"s1","title":"تولد سارا","titleEn":"Sara's birthday","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":"","sample":true},{"id":"s2","title":"سالگرد ازدواج","titleEn":"Wedding anniversary","cal":"persian","m":5,"d":12,"y":1395,"alarm":7,"note":"","sample":true},{"id":"s3","title":"سالگرد پدربزرگ","titleEn":"Baba Bozorg's memorial","cal":"persian","m":11,"d":3,"y":1380,"alarm":3,"note":"","sample":true},{"id":"s4","title":"تولد مامان","titleEn":"Maman's birthday","cal":"persian","m":12,"d":5,"y":1338,"alarm":3,"note":"","sample":true},{"id":"s5","title":"تولد کیان","titleEn":"Kian's birthday","cal":"persian","m":4,"d":2,"y":1400,"alarm":1,"note":"","sample":true}]"""

/** The test events fit for public pictures (the website): without the family sample s5. */
val PUBLIC_SAMPLES = SAMPLES.replace(Regex(""",\{"id":"s5"[^}]*\}"""), "")

/** Pinned dates for public pictures: dates of one's own, 6 and 8 days apart (rule pinned-dates-own-dates). */
val OWN_DATES = listOf("2026-12-28", "2027-01-03", "2027-01-11")

/** A store with the test events (or none, for a first run) in `lang`, and app state on [TODAY]. */
fun testState(lang: Lang, events: String? = SAMPLES, pins: List<String> = listOf(TODAY, "2026-12-21", "2027-03-21"), occasions: Boolean = true): AppState {
    val ctx = ApplicationProvider.getApplicationContext<Context>()
    val sp = ctx.getSharedPreferences("test-" + System.nanoTime(), Context.MODE_PRIVATE)
    sp.edit().apply { if (events != null) putString("events", events) }.commit()
    val store = Store.forTest(sp, listOf(if (lang == Lang.FA) "fa-IR" else "en-US"))
    store.prefs = Prefs(lang, mainCalendar(lang), occasions, defaultWeek(lang), MonthNames.IRANIAN)
    store.pins = pins
    return AppState(store) { TODAY }.also { it.select(TODAY) }
}

