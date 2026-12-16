package app.syberia.client

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.text.format.DateFormat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.Date

/**
 * Android's stand-in for the iPhone's lesson Live Activity: an ongoing
 * notification with the lesson of now and a countdown, which Android 16
 * promotes to a Live Update on the lock screen and in the status bar.
 *
 * The app sends the coming days lesson by lesson (Dart's
 * buildLiveLessonSchedule); an exact alarm moves the notification on to the
 * next one, so it stays right while the app is closed.
 */
object LessonNotification {
    private const val PREFERENCES = "siberia_live_lesson"
    private const val STATES_KEY = "states"
    private const val CHANNEL = "lesson_now"
    private const val NOTIFICATION_ID = 7301
    private const val ACTION_REFRESH = "app.syberia.client.LIVE_LESSON_REFRESH"

    fun register(context: Context, messenger: BinaryMessenger) {
        val app = context.applicationContext
        MethodChannel(messenger, "siberia/live_activity").setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    save(app, call.argument<String>("states"))
                    result.success(true)
                }
                "end" -> {
                    save(app, null)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Keeps [states] (a JSON list, soonest first; null ends it) and shows the one of now. */
    fun save(context: Context, states: String?) {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().apply {
            if (states == null) remove(STATES_KEY) else putString(STATES_KEY, states)
        }.apply()
        refresh(context)
    }

    /** Shows the state of now, or none, and wakes up when it changes. */
    fun refresh(context: Context) {
        val now = System.currentTimeMillis()
        val states = load(context).filter { it.getLong("to") > now }
        val current = states.firstOrNull()
        val notifications = NotificationManagerCompat.from(context)
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val wake = refreshIntent(context)
        if (current == null) {
            notifications.cancel(NOTIFICATION_ID)
            alarms.cancel(wake)
            return
        }
        val from = current.getLong("from")
        if (from > now) notifications.cancel(NOTIFICATION_ID) else post(context, current)
        val at = (if (from > now) from else current.getLong("to")) + 500
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, wake)
        } else {
            alarms.setWindow(AlarmManager.RTC_WAKEUP, at, 60_000, wake)
        }
    }

    private fun load(context: Context): List<JSONObject> {
        val raw = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .getString(STATES_KEY, null) ?: return emptyList()
        return try {
            val list = JSONArray(raw)
            (0 until list.length()).map { list.getJSONObject(it) }
        } catch (_: Exception) {
            emptyList()
        }
    }

    @SuppressLint("MissingPermission")
    private fun post(context: Context, state: JSONObject) {
        val notifications = NotificationManagerCompat.from(context)
        // Without the permission (Android 13+) nothing would show.
        if (!notifications.areNotificationsEnabled()) return
        val labels = state.optJSONObject("labels") ?: JSONObject()
        fun label(key: String, fallback: String) = labels.optString(key).ifEmpty { fallback }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, label("title", "Lekcja"), NotificationManager.IMPORTANCE_LOW)
                    .apply { setShowBadge(false) },
            )
        }
        val lessonNow = state.optString("phase") == "lesson"
        val time = DateFormat.getTimeFormat(context)
        fun at(key: String) = time.format(Date(state.getLong(key)))
        val index = state.optInt("index")
        val count = state.optInt("count")
        val lessonOf = label("lessonOf", "%d / %d")
            .replaceFirst("%d", index.toString())
            .replaceFirst("%d", count.toString())
        val text = listOfNotNull(
            label(if (lessonNow) "now" else "break", if (lessonNow) "Teraz" else "Przerwa"),
            lessonOf,
            "${at("start")}–${at("end")}",
            if (state.optBoolean("substitution")) label("substitution", "Zastępstwo") else null,
        ).joinToString(" · ")
        val next = state.optString("nextSubject").takeIf { it.isNotEmpty() && state.has("nextStart") }?.let {
            "${label("next", "Następna lekcja")}: " +
                listOf(it, at("nextStart"), state.optString("nextRoom"))
                    .filter { part -> part.isNotEmpty() }.joinToString(" · ")
        }
        val to = state.getLong("to")
        val countdown = label(if (lessonNow) "endsIn" else "startsIn", "%s").substringBefore("%s").trim()
        val builder = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(listOf(state.optString("subject"), state.optString("room"))
                .filter { it.isNotEmpty() }.joinToString(" · "))
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(listOfNotNull(text, next).joinToString("\n")))
            .setSubText(countdown.ifEmpty { null })
            .setWhen(to)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setChronometerCountDown(true)
            .setProgress(count, if (lessonNow) index else index - 1, false)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            // Gone a minute after it ends if the alarm is late, never counting past zero for long.
            .setTimeoutAfter(to - System.currentTimeMillis() + 60_000)
            .setContentIntent(openApp(context))
            // Android 16 shows it as a Live Update: on the lock screen and as a chip in the status bar.
            .addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
        notifications.notify(NOTIFICATION_ID, builder.build())
    }

    private fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun refreshIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, LessonNotificationReceiver::class.java).setAction(ACTION_REFRESH),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
}

/** Moves the lesson notification on, and puts it back after a restart or an update. */
class LessonNotificationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        LessonNotification.refresh(context)
    }
}
