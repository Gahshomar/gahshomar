package org.gahshomar.wear

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.test.core.app.ApplicationProvider
import com.google.android.gms.wearable.DataMap
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.shared.Store
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** Personal events reach the watch as the phone app sends them (testdata/watch-sync.json, checked by its WatchSyncTest). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class PhoneSyncTest {
    private val ctx = ApplicationProvider.getApplicationContext<Context>()
    private val steps = JSONArray(File("../testdata/watch-sync.json").readText()).let { a -> (0 until a.length()).map(a::getJSONObject) }

    private fun arrive(step: String) = applyPhoneState(ctx, DataMap().apply {
        val sent = steps.first { it.getString("step") == step }.getJSONObject("sent")
        sent.keys().forEach { k -> sent.get(k).let { v -> if (v is Boolean) putBoolean(k, v) else putString(k, v as String) } }
    })

    private fun Store.shown() = book.events().map { Triple(it.title, it.month.toInt(), it.day.toInt()) }

    @Test fun addedChangedAndDeleted() {
        val s = testStore(Lang.EN)
        arrive("added")
        assertEquals(listOf(Triple("Arash's birthday", 10, 5)), s.shown())
        arrive("another added")
        assertEquals(setOf("Arash's birthday", "تولد مینا"), s.shown().map { it.first }.toSet())
        arrive("changed")
        assertEquals(setOf(Triple("Arash", 10, 9), Triple("تولد مینا", 11, 12)), s.shown().toSet())
        arrive("deleted")
        assertEquals(listOf(Triple("Arash", 10, 9)), s.shown())
        arrive("settings changed")
        assertEquals(Triple(Lang.FA, MonthNames.AFGHAN, false), s.prefs.run { Triple(lang, names, occasions) })
        arrive("last one deleted")
        assertEquals(emptyList<Any>(), s.shown())
    }

    /** Away for several changes, the watch gets only the last state, and ends up the same. */
    @Test fun afterBeingAway() {
        val s = testStore(Lang.EN)
        arrive("added")
        arrive("settings changed")
        assertEquals(listOf(Triple("Arash", 10, 9)), s.shown())
        assertEquals(Lang.FA, s.prefs.lang)
    }

    /** Wear OS starts the app's service when the phone's data arrives, also with the app closed. */
    @Test fun theSystemFindsTheListener() {
        val arrived = Intent("com.google.android.gms.wearable.DATA_CHANGED", Uri.parse("wear://phone$WATCH_PATH"))
        val found = ctx.packageManager.queryIntentServices(arrived, 0).map { it.serviceInfo }
        assertEquals(listOf(PhoneSyncService::class.java.name to true), found.map { it.name to it.exported })
    }
}
