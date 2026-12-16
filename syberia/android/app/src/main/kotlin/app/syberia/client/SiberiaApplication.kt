package app.syberia.client

import android.app.Application
import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject

/**
 * Applies home widget updates written by the headless WorkManager isolate.
 *
 * WorkManager runs Dart in a background FlutterEngine where MainActivity's
 * HomeWidgetChannel is not attached. The background task writes the refreshed
 * timetable payload to FlutterSharedPreferences, and this listener forwards it
 * to NextLessonWidgetProvider immediately.
 *
 * The key is written by Dart's legacy SharedPreferences API, which keeps its
 * values in the FlutterSharedPreferences file with the "flutter." prefix.
 * SharedPreferencesAsync stores elsewhere, so the Dart side must not move
 * this key to it. The lesson notification's schedule comes the same way.
 */
class SiberiaApplication : Application() {
    private var flutterPreferences: SharedPreferences? = null

    private val widgetListener =
        SharedPreferences.OnSharedPreferenceChangeListener { prefs, key ->
            if (key == BACKGROUND_WIDGET_KEY) {
                applyPendingWidgetUpdate(prefs)
            }
            if (key == BACKGROUND_LIVE_KEY) {
                applyPendingLiveLessons(prefs)
            }
        }

    override fun onCreate() {
        super.onCreate()
        val prefs = getSharedPreferences(FLUTTER_PREFERENCES, Context.MODE_PRIVATE)
        flutterPreferences = prefs
        prefs.registerOnSharedPreferenceChangeListener(widgetListener)
        applyPendingWidgetUpdate(prefs)
        applyPendingLiveLessons(prefs)
    }

    private fun applyPendingLiveLessons(prefs: SharedPreferences) {
        val raw = prefs.getString(BACKGROUND_LIVE_KEY, null) ?: return
        prefs.edit().remove(BACKGROUND_LIVE_KEY).apply()
        LessonNotification.save(this, raw)
    }

    private fun applyPendingWidgetUpdate(prefs: SharedPreferences) {
        val raw = prefs.getString(BACKGROUND_WIDGET_KEY, null) ?: return
        prefs.edit().remove(BACKGROUND_WIDGET_KEY).apply()
        try {
            val json = JSONObject(raw)
            val payload = json.optString("payload", "")
            if (payload.isEmpty()) return
            val profilesJson = json.optJSONObject("profiles")
            val profiles = buildMap {
                if (profilesJson != null) {
                    val keys = profilesJson.keys()
                    while (keys.hasNext()) {
                        val id = keys.next()
                        val value = profilesJson.optString(id, "")
                        if (value.isNotEmpty()) put(id, value)
                    }
                }
            }
            NextLessonWidgetProvider.savePayload(this, payload, profiles)
        } catch (_: Throwable) {
            // A malformed background payload must not crash the app process.
        }
    }

    companion object {
        private const val FLUTTER_PREFERENCES = "FlutterSharedPreferences"
        private const val BACKGROUND_WIDGET_KEY = "flutter.background_widget_payload_v1"
        private const val BACKGROUND_LIVE_KEY = "flutter.background_live_lessons_v1"
    }
}
