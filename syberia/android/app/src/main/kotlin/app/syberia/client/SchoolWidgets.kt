package app.syberia.client

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.format.DateFormat
import android.text.style.ForegroundColorSpan
import android.text.style.StyleSpan
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Date
import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.min

/** The school widgets besides Next lesson, as on the iPhone. */
enum class SchoolKind(val provider: Class<out SchoolWidgetProvider>) {
    DAY_PLAN(DayPlanWidget::class.java),
    TESTS(TestsWidget::class.java),
    HOMEWORK(HomeworkWidget::class.java),
    LUCKY(LuckyWidget::class.java),
    GRADES(GradesWidget::class.java),
    AVERAGE(AverageWidget::class.java),
    MESSAGES(MessagesWidget::class.java),
    BREAKS(BreakWidget::class.java),
    ATTENDANCE(AttendanceWidget::class.java),
    TOMORROW(TomorrowWidget::class.java),
}

/**
 * One school widget. They read what the app writes for Next lesson, in the
 * theme chosen for widgets that nobody set up, and redraw themselves when a
 * lesson starts or ends and at midnight.
 */
abstract class SchoolWidgetProvider(private val kind: SchoolKind) : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == SchoolWidgets.ACTION_REFRESH) SchoolWidgets.refreshAll(context) else super.onReceive(context, intent)
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { SchoolWidgets.render(context, manager, it, kind) }
        SchoolWidgets.scheduleRefresh(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, newOptions: Bundle) {
        SchoolWidgets.render(context, manager, id, kind)
    }
}

class DayPlanWidget : SchoolWidgetProvider(SchoolKind.DAY_PLAN)
class TestsWidget : SchoolWidgetProvider(SchoolKind.TESTS)
class HomeworkWidget : SchoolWidgetProvider(SchoolKind.HOMEWORK)
class LuckyWidget : SchoolWidgetProvider(SchoolKind.LUCKY)
class GradesWidget : SchoolWidgetProvider(SchoolKind.GRADES)
class AverageWidget : SchoolWidgetProvider(SchoolKind.AVERAGE)
class MessagesWidget : SchoolWidgetProvider(SchoolKind.MESSAGES)
class BreakWidget : SchoolWidgetProvider(SchoolKind.BREAKS)
class AttendanceWidget : SchoolWidgetProvider(SchoolKind.ATTENDANCE)
class TomorrowWidget : SchoolWidgetProvider(SchoolKind.TOMORROW)

object SchoolWidgets {
    const val ACTION_REFRESH = "app.syberia.client.SCHOOL_WIDGETS_REFRESH"

    /** Redraws every placed school widget, after the app wrote new data or the theme changed. */
    fun refreshAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        SchoolKind.values().forEach { kind ->
            ids(context, kind).forEach { render(context, manager, it, kind) }
        }
        scheduleRefresh(context)
    }

    fun render(context: Context, manager: AppWidgetManager, id: Int, kind: SchoolKind) {
        val cards = SchoolCards(context, load(context), System.currentTimeMillis())
        manager.updateAppWidget(id, sizedViews(manager.getAppWidgetOptions(id)) { w, h -> cards.build(kind, w, h) })
    }

    /** Wakes the widgets at the next lesson start or end, or at midnight. */
    fun scheduleRefresh(context: Context) {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, DayPlanWidget::class.java).setAction(ACTION_REFRESH),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        if (SchoolKind.values().all { ids(context, it).isEmpty() }) {
            alarms.cancel(intent)
            return
        }
        val now = System.currentTimeMillis()
        val zone = ZoneId.systemDefault()
        val midnight = LocalDate.now(zone).plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
        val lessons = load(context)?.optJSONArray("lessons") ?: JSONArray()
        val next = (0 until lessons.length())
            .mapNotNull { lessons.optJSONObject(it) }
            .flatMap { listOf(it.optLong("start"), it.optLong("end")) }
            .filter { it > now }
            .plus(midnight)
            .min()
        alarms.setWindow(AlarmManager.RTC, next + 1_000, 60_000, intent)
    }

    private fun ids(context: Context, kind: SchoolKind): IntArray =
        AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, kind.provider))

    private fun load(context: Context): JSONObject? {
        val raw = context.getSharedPreferences(WidgetConfig.PREFERENCES, Context.MODE_PRIVATE)
            .getString(NextLessonWidgetProvider.PAYLOAD_KEY, null) ?: return null
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            null
        }
    }
}

private class Row(
    val title: String,
    val lead: String? = null,
    val leadWarn: Boolean = false,
    val over: String? = null,
    val overWarn: Boolean = false,
    val badge: String? = null,
    val sub: String? = null,
    val trail: String? = null,
    val trailWarn: Boolean = false,
    val timer: Long? = null,
    val line: Boolean = false,
    val now: Boolean = false,
    val past: Boolean = false,
)

private class Chip(val value: String, val n: Double?, val subject: String, val day: String)

/** What one widget shows; the parts left null stay hidden. */
private class Card(
    val title: String,
    val trailing: String? = null,
    val badge: String? = null,
    val big: String? = null,
    val bigSp: Float = 40f,
    val bigLines: Int = 1,
    val caption: String? = null,
    val body: String? = null,
    val bodySp: Float = 14f,
    /** An empty state, or "open the app", in the quieter colour. */
    val muted: Boolean = false,
    val progress: Pair<Int, Int>? = null,
    val chips: List<Chip> = emptyList(),
    val rows: List<Row> = emptyList(),
    val footer: CharSequence? = null,
    val footerWarn: Boolean = false,
    val centered: Boolean = false,
)

/** Builds the school widgets from the app's payload, like SchoolWidgets.swift on the iPhone. */
private class SchoolCards(private val context: Context, private val payload: JSONObject?, private val now: Long) {
    private val zone = ZoneId.systemDefault()
    private val today = LocalDate.now(zone)
    private val locale = payload?.optString("locale")?.takeIf { it.isNotEmpty() }?.let(Locale::forLanguageTag)
        ?: Locale.getDefault()
    private val labels = payload?.optJSONObject("labels")
    private val palette = WidgetPalette.of(WidgetConfig.defaultTheme(context))
    private val timeFormat = DateFormat.getTimeFormat(context)
    private val fontScale = context.resources.configuration.fontScale
    private val density = context.resources.displayMetrics.density
    private val openApp = context.getString(R.string.school_widget_open_app)

    private class Lesson(val subject: String, val room: String, val start: Long, val end: Long, val substitution: Boolean)

    private class Item(val subject: String, val title: String, val type: String, val day: Long, val lesson: Int?)

    private val lessons = objects("lessons").map {
        Lesson(it.optString("subject"), it.optString("room"), it.optLong("start"), it.optLong("end"), it.optBoolean("substitution"))
    }.sortedBy { it.start }

    private fun items(key: String) = objects(key).map {
        Item(it.optString("subject"), it.optString("title"), it.optString("type"), it.optLong("day"),
            if (it.has("lesson")) it.optInt("lesson") else null)
    }

    private val upcomingTests = items("tests").filter { !date(it.day).isBefore(today) }
    private val upcomingHomework = items("homework").filter { !date(it.day).isBefore(today) }

    fun build(kind: SchoolKind, width: Float, height: Float): RemoteViews {
        val card = when (kind) {
            SchoolKind.DAY_PLAN -> dayPlan(height)
            SchoolKind.TESTS -> tests(width, height)
            SchoolKind.HOMEWORK -> homework(width, height)
            SchoolKind.LUCKY -> lucky()
            SchoolKind.GRADES -> grades(width)
            SchoolKind.AVERAGE -> average()
            SchoolKind.MESSAGES -> messages()
            SchoolKind.BREAKS -> breaks()
            SchoolKind.ATTENDANCE -> attendance()
            SchoolKind.TOMORROW -> tomorrow()
        }
        return views(card)
    }

    // Widgets

    private fun dayPlan(height: Float): Card {
        val day = if (lessons.any { date(it.start) == today && it.end > now }) today
        else lessons.firstOrNull { it.start > now }?.let { date(it.start) }
        if (day == null) {
            return Card(weekday(today), body = emptyText(label("noLessons")), muted = true)
        }
        val all = lessons.filter { date(it.start) == day }
        val dayTests = items("tests").filter { date(it.day) == day }
        val isToday = day == today
        val current = all.indexOfFirst { it.end > now }.takeIf { isToday && it >= 0 }
        val fit = rowsFitting(height, used = 14f, rowHeight = 8 + line(13f)).coerceAtLeast(1)
        // Keep the lesson of now in sight when the day does not fit.
        val from = ((current ?: 0) - 1).coerceIn(0, maxOf(0, all.size - fit))
        val rows = all.withIndex().drop(from).take(fit).map { (index, lesson) ->
            val lessonNow = isToday && lesson.start <= now && lesson.end > now
            val test = dayTests.firstOrNull { it.lesson == index + 1 }
                ?: dayTests.firstOrNull { it.lesson == null && it.subject == lesson.subject }
            Row(
                title = lesson.subject,
                lead = time(lesson.start),
                badge = test?.let { it.type.ifEmpty { label("tests", "Sprawdzian") } },
                timer = if (lessonNow) lesson.end else null,
                trail = when {
                    lesson.substitution -> label("substitution", "Zastępstwo")
                    lesson.room.isNotEmpty() -> "s. ${lesson.room}"
                    else -> null
                },
                trailWarn = lesson.substitution,
                now = lessonNow,
                past = isToday && lesson.end <= now,
            )
        }
        return Card(
            title = if (isToday) weekday(day) else "${dayName(day)} · ${weekday(day)}",
            trailing = if (current != null) fill(label("lessonOf", "%d / %d"), current + 1, all.size) else lessonsText(all.size),
            progress = if (isToday) all.count { it.end <= now } to all.size else null,
            rows = rows,
        )
    }

    private fun tests(width: Float, height: Float): Card {
        val wide = width >= WIDE
        val title = label("tests", context.getString(R.string.school_widget_tests_name))
        if (upcomingTests.isEmpty()) return Card(title, body = emptyText(label("noTests")), muted = true)
        val fit = rowsFitting(height, used = 0f, rowHeight = 9 + line(13f) + line(12f) + if (wide) 0f else line(11f))
        val rows = upcomingTests.take(fit.coerceIn(1, 4)).mapIndexed { index, test ->
            val soon = daysUntil(test.day) <= 1
            Row(
                title = if (wide && test.type.isNotEmpty()) "${test.subject} · ${test.type.lowercase(locale)}" else test.subject,
                lead = if (wide) dayName(date(test.day)) else null,
                leadWarn = soon,
                over = if (wide) null else dayName(date(test.day)),
                overWarn = soon,
                sub = test.title,
                line = index > 0,
            )
        }
        return Card(title, trailing = if (wide) upcomingTests.size.toString() else null, rows = rows)
    }

    private fun homework(width: Float, height: Float): Card {
        val title = label("homework", context.getString(R.string.school_widget_homework_name))
        val items = upcomingHomework
        if (items.isEmpty()) return Card(title, body = emptyText(label("noHomework")), muted = true)
        val wide = width >= WIDE
        val fit = rowsFitting(height, used = 4 + line(40f) + line(12f), rowHeight = 8 + line(13f) + if (wide) line(11f) else 0f)
        val rows = items.take(fit.coerceIn(0, 4)).map { item ->
            if (wide) {
                Row(
                    title = "${item.subject}: ${item.title}",
                    over = dayName(date(item.day)),
                    overWarn = daysUntil(item.day) <= 1,
                )
            } else {
                Row(title = "${item.subject} · ${dayName(date(item.day)).lowercase(locale)}")
            }
        }
        return Card(title, big = items.size.toString(), bigSp = 44f, caption = label("toDo"), rows = rows)
    }

    private fun lucky(): Card {
        val title = label("lucky", context.getString(R.string.school_widget_lucky_name))
        val lucky = payload?.optJSONObject("lucky")?.takeIf { !date(it.optLong("day")).isBefore(today) }
            ?: return Card(title, big = "–", bigSp = 52f, caption = emptyText(label("noLucky")), centered = true)
        return Card(
            title,
            big = lucky.optInt("number").toString(),
            bigSp = 60f,
            caption = dayName(date(lucky.optLong("day"))),
            centered = true,
        )
    }

    private fun grades(width: Float): Card {
        val all = objects("grades")
        val fresh = all.count { daysUntil(it.optLong("day")) >= -1 }
        val title = label("grades", context.getString(R.string.school_widget_grades_name))
        val badge = if (fresh > 0) fill(label("newGrades", "%d"), fresh) else null
        if (all.isEmpty()) return Card(title, badge = badge, body = emptyText(label("noGrades")), muted = true)
        val chips = all.take(min(4, ((width - 2 * PADDING) / 56).toInt()).coerceAtLeast(1)).map {
            Chip(
                value = it.optString("value"),
                n = if (it.has("n") && !it.isNull("n")) it.optDouble("n") else null,
                subject = it.optString("subject"),
                day = pastDay(date(it.optLong("day"))),
            )
        }
        return Card(title, badge = badge, chips = chips)
    }

    private fun average(): Card {
        val title = label("average", context.getString(R.string.school_widget_average_name))
        val average = payload?.optJSONObject("average")
            ?: return Card(title, body = emptyText(label("noGrades")), muted = true)
        val overall = average.optDouble("overall")
        val change = if (average.has("weekAgo") && !average.isNull("weekAgo")) overall - average.optDouble("weekAgo") else 0.0
        val lowest = average.optString("lowestSubject").takeIf { it.isNotEmpty() && average.has("lowest") }
        return Card(
            title,
            big = number(overall),
            caption = if (abs(change) >= 0.005) {
                fill(label("weekChange", "%s"), (if (change > 0) "+" else "−") + number(abs(change)))
            } else {
                null
            },
            footer = lowest?.let { lines(label("lowest"), "$it ${number(average.optDouble("lowest"))}") },
        )
    }

    private fun messages(): Card {
        val mail = payload?.optJSONObject("mail")
        val title = label("messages", context.getString(R.string.school_widget_messages_name))
        val unread = mail?.optInt("unread") ?: 0
        val announcements = mail?.optInt("announcements") ?: 0
        val latest = mail?.optJSONObject("latest")
        val at = latest?.optLong("at") ?: 0L
        return Card(
            title,
            badge = if (unread > 0) unread.toString() else null,
            caption = latest?.let { "${it.optString("sender")} · ${if (date(at) == today) time(at) else shortDate(date(at))}" },
            body = latest?.optString("subject") ?: emptyText(label("allRead")),
            muted = latest == null,
            footer = if (announcements > 0) fill(label("announcements", "%d"), announcements) else null,
        )
    }

    private fun breaks(): Card {
        val title = label("untilBreak", context.getString(R.string.school_widget_breaks_name))
        val next = objects("breaks").firstOrNull { !date(it.optLong("to")).isBefore(today) }
            ?: return Card(title, body = emptyText(label("noBreaks")), muted = true)
        val start = date(next.optLong("from"))
        val end = date(next.optLong("to"))
        val left = maxOf(0, daysUntil(next.optLong("from")))
        val name = next.optString("name").ifEmpty { label("daysOff") }
        return Card(
            title,
            big = if (left == 0) fill(label("onBreak", "%s"), shortDate(end)) else days(left),
            bigSp = if (left == 0) 22f else 40f,
            bigLines = 2,
            body = name,
            bodySp = 13f,
            footer = "${shortDate(start)} – ${shortDate(end)}",
        )
    }

    private fun attendance(): Card {
        val title = label("attendance", context.getString(R.string.school_widget_attendance_name))
        val attendance = payload?.optJSONObject("attendance")
            ?: return Card(title, body = if (payload == null) openApp else "–", muted = true)
        val percent = attendance.optDouble("percent")
        val unexcused = attendance.optInt("unexcused")
        return Card(
            title,
            big = "${number(percent, 0)}%",
            progress = percent.toInt() to 100,
            footer = if (unexcused > 0) fill(label("unexcused", "%d"), unexcused) else label("allExcused"),
            footerWarn = unexcused > 0,
        )
    }

    private fun tomorrow(): Card {
        val day = lessons.firstOrNull { date(it.start).isAfter(today) }?.let { date(it.start) }
            ?: return Card(label("tomorrow", "Jutro"), body = emptyText(label("freeTomorrow")), muted = true)
        val dayLessons = lessons.filter { date(it.start) == day }
        val first = dayLessons.first()
        val test = items("tests").firstOrNull { date(it.day) == day }
        val warn = context.getColor(palette.warning)
        val footer = SpannableStringBuilder().apply {
            bold(this, if (first.room.isEmpty()) first.subject else "${first.subject} · s. ${first.room}", context.getColor(palette.text))
            if (test != null) {
                append('\n')
                bold(this, listOf(test.type, test.subject).filter { it.isNotEmpty() }.joinToString(": "), warn)
            }
        }
        return Card(
            title = dayName(day),
            trailing = if (ChronoUnit.DAYS.between(today, day) == 1L) weekday(day) else null,
            big = time(first.start),
            bigSp = 36f,
            caption = listOfNotNull(lessonsText(dayLessons.size), fill(label("until", "%s"), time(dayLessons.last().end)))
                .joinToString(", "),
            footer = footer,
        )
    }

    // Views

    private fun views(card: Card): RemoteViews = RemoteViews(context.packageName, R.layout.widget_school).apply {
        setInt(android.R.id.background, "setBackgroundResource", palette.background)
        setInt(android.R.id.background, "setGravity", if (card.centered) Gravity.CENTER_HORIZONTAL else Gravity.START)
        setOnClickPendingIntent(android.R.id.background, openAppIntent())
        text(R.id.school_title, card.title, palette.text)
        text(R.id.school_trailing, card.trailing, palette.text2)
        text(R.id.school_badge, card.badge, null)
        text(R.id.school_big, card.big, palette.text)
        setTextViewTextSize(R.id.school_big, TypedValue.COMPLEX_UNIT_SP, card.bigSp)
        setInt(R.id.school_big, "setMaxLines", card.bigLines)
        text(R.id.school_caption, card.caption, palette.text2)
        text(R.id.school_body, card.body, if (card.muted) palette.text2 else palette.text)
        setTextViewTextSize(R.id.school_body, TypedValue.COMPLEX_UNIT_SP, card.bodySp)
        text(R.id.school_footer, card.footer, if (card.footerWarn) palette.warning else palette.text2)
        val progress = card.progress
        setViewVisibility(R.id.school_progress, if (progress == null) View.GONE else View.VISIBLE)
        if (progress != null) {
            setProgressBar(R.id.school_progress, progress.second, progress.first, false)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                setColorStateList(R.id.school_progress, "setProgressTintList", palette.text)
                setColorStateList(R.id.school_progress, "setProgressBackgroundTintList", palette.text2)
            }
        }
        removeAllViews(R.id.school_chips)
        setViewVisibility(R.id.school_chips, if (card.chips.isEmpty()) View.GONE else View.VISIBLE)
        card.chips.forEach { addView(R.id.school_chips, chip(it)) }
        removeAllViews(R.id.school_rows)
        card.rows.forEach { addView(R.id.school_rows, row(it)) }
    }

    private fun row(row: Row) = RemoteViews(context.packageName, R.layout.widget_school_row).apply {
        setViewVisibility(R.id.school_row_line, if (row.line) View.VISIBLE else View.GONE)
        setInt(R.id.school_row_line, "setBackgroundResource", palette.line)
        text(R.id.school_row_lead, row.lead, if (row.leadWarn) palette.warning else palette.text)
        text(R.id.school_row_over, row.over, if (row.overWarn) palette.warning else palette.text2)
        text(R.id.school_row_title, row.title, palette.text)
        text(R.id.school_row_badge, row.badge, null)
        text(R.id.school_row_sub, row.sub, palette.text2)
        text(R.id.school_row_trail, row.trail.takeIf { row.timer == null }, if (row.trailWarn) palette.warning else palette.text2)
        val timer = row.timer
        setViewVisibility(R.id.school_row_timer, if (timer == null) View.GONE else View.VISIBLE)
        if (timer != null) {
            setChronometer(R.id.school_row_timer, SystemClock.elapsedRealtime() + (timer - now), null, true)
            setChronometerCountDown(R.id.school_row_timer, true)
            color(R.id.school_row_timer, palette.text)
        }
        if (row.now) {
            val pad = (8 * density).toInt()
            setInt(R.id.school_row, "setBackgroundResource", palette.pill)
            setViewPadding(R.id.school_row, pad, (4 * density).toInt(), pad, (4 * density).toInt())
        }
        if (row.past) setFloat(R.id.school_row, "setAlpha", 0.45f)
    }

    private fun chip(chip: Chip) = RemoteViews(context.packageName, R.layout.widget_grade_chip).apply {
        val grade = chip.n?.let { floor(it).toInt() }
        setTextViewText(R.id.grade_value, chip.value)
        setInt(R.id.grade_value, "setBackgroundResource", when {
            grade == null -> R.drawable.widget_grade_none
            grade <= 1 -> R.drawable.widget_grade_1
            grade == 2 -> R.drawable.widget_grade_2
            grade == 3 -> R.drawable.widget_grade_3
            grade == 4 -> R.drawable.widget_grade_4
            grade == 5 -> R.drawable.widget_grade_5
            else -> R.drawable.widget_grade_6
        })
        setTextColor(R.id.grade_value, when (grade) {
            3 -> 0xFF2A1E00.toInt()
            4 -> 0xFF10220A.toInt()
            else -> Color.WHITE
        })
        text(R.id.grade_subject, chip.subject, palette.text)
        text(R.id.grade_day, chip.day, palette.text2)
    }

    /** Shows [value] in [id] in the colour [colorRes] (null keeps the layout's), or hides it. */
    private fun RemoteViews.text(id: Int, value: CharSequence?, colorRes: Int?) {
        setViewVisibility(id, if (value.isNullOrEmpty()) View.GONE else View.VISIBLE)
        setTextViewText(id, value ?: "")
        if (colorRes != null) color(id, colorRes)
    }

    private fun RemoteViews.color(id: Int, colorRes: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Resolved by the launcher, so day and night variants follow the system.
            setColorStateList(id, "setTextColor", colorRes)
        } else {
            setTextColor(id, context.getColor(colorRes))
        }
    }

    private fun openAppIntent(): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    // Text

    private fun objects(key: String): List<JSONObject> {
        val list: JSONArray = payload?.optJSONArray(key) ?: return emptyList()
        return (0 until list.length()).mapNotNull { list.optJSONObject(it) }
    }

    /** The app's text for [key], or [fallback] before the app has written one. */
    private fun label(key: String, fallback: String = "") = labels?.optString(key)?.takeIf { it.isNotEmpty() } ?: fallback

    /** What an empty widget says: [empty], or to open the app before it has written anything. */
    private fun emptyText(empty: String) = if (payload == null) openApp else empty

    /** [template] with each "%d" or "%s" replaced by the next of [values]. */
    private fun fill(template: String, vararg values: Any): String = values.fold(template) { text, value ->
        val at = listOf(text.indexOf("%d"), text.indexOf("%s")).filter { it >= 0 }.minOrNull() ?: return@fold text
        text.replaceRange(at, at + 2, value.toString())
    }

    private val language get() = locale.language

    private fun few(n: Int) = n % 10 in 2..4 && n % 100 !in 12..14

    /** "3 dni", in the form the language needs. */
    private fun days(n: Int): String {
        val key = when (language) {
            "ru", "uk" -> if (n % 10 == 1 && n % 100 != 11) "daysOne" else if (few(n)) "daysFew" else "daysMany"
            "pl" -> if (n == 1) "daysOne" else if (few(n)) "daysFew" else "daysMany"
            else -> if (n == 1) "daysOne" else "daysMany"
        }
        return fill(label(key, "%d"), n)
    }

    /** "7 lekcji", or null for a single lesson. */
    private fun lessonsText(n: Int): String? {
        if (n <= 1) return null
        return label(if (few(n)) "lessonsFew" else "lessonsMany").takeIf { it.isNotEmpty() }?.let { fill(it, n) }
    }

    private fun date(millis: Long): LocalDate = Instant.ofEpochMilli(millis).atZone(zone).toLocalDate()

    private fun daysUntil(millis: Long) = ChronoUnit.DAYS.between(today, date(millis)).toInt()

    /** "Dziś", "Jutro" or "śr. 16". */
    private fun dayName(day: LocalDate) = when (day) {
        today -> label("today", "Dziś")
        today.plusDays(1) -> label("tomorrow", "Jutro")
        else -> DateTimeFormatter.ofPattern("EEE d", locale).format(day)
    }

    /** "Dziś" or "11 gru", for something that already happened. */
    private fun pastDay(day: LocalDate) = if (day == today) label("today", "Dziś") else shortDate(day)

    private fun shortDate(day: LocalDate) = DateTimeFormatter.ofPattern("d MMM", locale).format(day)

    private fun weekday(day: LocalDate) =
        DateTimeFormatter.ofPattern("EEEE", locale).format(day).replaceFirstChar { it.titlecase(locale) }

    private fun time(millis: Long): String = timeFormat.format(Date(millis))

    private fun number(value: Double, digits: Int = 2) = String.format(locale, "%.${digits}f", value)

    /** [label] above [value] in bold, for the foot of a widget. */
    private fun lines(label: String, value: String) = SpannableStringBuilder(label).apply {
        append('\n')
        bold(this, value, context.getColor(palette.text))
    }

    private fun bold(text: SpannableStringBuilder, value: String, color: Int) {
        val start = text.length
        text.append(value)
        text.setSpan(StyleSpan(Typeface.BOLD), start, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        text.setSpan(ForegroundColorSpan(color), start, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }

    // Sizes in dp

    private fun line(sp: Float) = sp * fontScale * 1.3f

    /** How many rows of [rowHeight] fit under the header and [used] in a widget [height] tall. */
    private fun rowsFitting(height: Float, used: Float, rowHeight: Float) =
        ((height - 2 * PADDING - line(13f) - 4 - used) / rowHeight).toInt().coerceAtLeast(0)

    companion object {
        /** The widget's padding, as @dimen/widget_padding. */
        const val PADDING = 16f

        /** From this width a widget shows what the iPhone's medium size does. */
        const val WIDE = 220f
    }
}
