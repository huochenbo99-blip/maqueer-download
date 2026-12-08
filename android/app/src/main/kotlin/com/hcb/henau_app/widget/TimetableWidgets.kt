package com.hcb.henau_app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import com.hcb.henau_app.MainActivity
import com.hcb.henau_app.R
import org.json.JSONArray
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

data class WCourse(
    val name: String,
    val location: String,
    val weekday: Int,
    val periods: List<Int>,
    val weeks: List<Int>,
    val color: Int,
)

data class TimetableSnapshot(val week: Int, val courses: List<WCourse>)

/** 今日课程 2×2：显示今天全部课程，自动标出正在上 / 下一节课。 */
object TimetableWidgets {
    const val ACTION_REFRESH = "com.hcb.henau_app.widget.REFRESH"

    private const val PREFS = "FlutterSharedPreferences"
    private const val KEY_TIMETABLE = "flutter.jw_timetable"
    private const val KEY_CALENDAR = "flutter.jw_calendar_start"

    private val PERIOD_START = arrayOf(
        "08:00", "08:55", "10:00", "10:55", "14:30", "15:25",
        "16:30", "17:25", "19:00", "19:55", "20:50",
    )
    private val PERIOD_END = arrayOf(
        "08:45", "09:40", "10:45", "11:40", "15:15", "16:10",
        "17:15", "18:10", "19:45", "20:40", "21:35",
    )
    private val COLORS = intArrayOf(
        R.drawable.widget_block_0,
        R.drawable.widget_block_1,
        R.drawable.widget_block_2,
        R.drawable.widget_block_3,
        R.drawable.widget_block_4,
        R.drawable.widget_block_5,
        R.drawable.widget_block_6,
        R.drawable.widget_block_7,
    )
    private val TEXT_COLOR = Color.rgb(51, 64, 58)
    private val MUTED = Color.rgb(107, 114, 128)
    private val ACCENT = Color.rgb(47, 125, 79)

    fun updateAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, TodayWidget2x2Provider::class.java))
        if (ids.isEmpty()) return
        val snapshot = load(context)
        for (id in ids) {
            manager.updateAppWidget(id, build(context, id, snapshot))
        }
    }

    private fun build(context: Context, appWidgetId: Int, snapshot: TimetableSnapshot): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_today_2x2)
        val open = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        views.setOnClickPendingIntent(
            R.id.widget_root,
            PendingIntent.getActivity(
                context,
                appWidgetId,
                open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
        renderToday(views, snapshot)
        return views
    }

    private fun renderToday(views: RemoteViews, snapshot: TimetableSnapshot) {
        val today = todayWeekday()
        val list = coursesOfDay(snapshot, today)
        views.setTextViewText(R.id.widget_title, "今日 · 第${snapshot.week}周 周${weekdayCn(today)}")
        views.setViewVisibility(R.id.widget_empty, if (list.isEmpty()) View.VISIBLE else View.GONE)
        views.setViewVisibility(R.id.widget_more, View.GONE)

        val now = nowMinutes()
        val current = list.indexOfFirst { now in courseStartMin(it) until courseEndMin(it) }
        val next = list.indexOfFirst { courseStartMin(it) > now }
        val highlight = if (current >= 0) current else next
        views.setTextViewText(
            R.id.widget_tag,
            when {
                current >= 0 -> "上课中"
                next >= 0 -> "下一节"
                else -> "已结束"
            },
        )
        views.setTextColor(R.id.widget_tag, ACCENT)

        val rows = intArrayOf(
            R.id.widget_t_row_1, R.id.widget_t_row_2, R.id.widget_t_row_3,
            R.id.widget_t_row_4, R.id.widget_t_row_5,
        )
        val times = intArrayOf(
            R.id.widget_t_time_1, R.id.widget_t_time_2, R.id.widget_t_time_3,
            R.id.widget_t_time_4, R.id.widget_t_time_5,
        )
        val texts = intArrayOf(
            R.id.widget_t_text_1, R.id.widget_t_text_2, R.id.widget_t_text_3,
            R.id.widget_t_text_4, R.id.widget_t_text_5,
        )
        for (i in rows.indices) {
            if (i >= list.size) {
                views.setViewVisibility(rows[i], View.GONE)
                continue
            }
            val c = list[i]
            views.setViewVisibility(rows[i], View.VISIBLE)
            views.setInt(
                rows[i],
                "setBackgroundResource",
                if (i == highlight) R.drawable.widget_row_highlight else block(c.color),
            )
            views.setTextViewText(times[i], startTime(c))
            views.setTextColor(times[i], if (i == highlight) ACCENT else MUTED)
            val room = if (c.location.isNotBlank()) " · ${c.location}" else ""
            views.setTextViewText(texts[i], "${if (i == highlight) "▶ " else ""}${c.name}$room")
            views.setTextColor(texts[i], if (i == highlight) ACCENT else TEXT_COLOR)
        }
        if (list.size > rows.size) {
            views.setViewVisibility(R.id.widget_more, View.VISIBLE)
            views.setTextViewText(R.id.widget_more, "还有 ${list.size - rows.size} 节未显示")
        }
    }

    // ---------------- 数据读取 ----------------

    fun load(context: Context): TimetableSnapshot {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_TIMETABLE, null)
        val start = prefs.getString(KEY_CALENDAR, "") ?: ""
        val week = currentWeek(start)
        if (raw.isNullOrBlank()) return TimetableSnapshot(week, emptyList())
        return try {
            val arr = JSONArray(raw)
            val list = ArrayList<WCourse>(arr.length())
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                list.add(
                    WCourse(
                        name = o.optString("name"),
                        location = o.optString("location"),
                        weekday = o.optInt("weekday", 1),
                        periods = intList(o.optJSONArray("periods")),
                        weeks = intList(o.optJSONArray("weeks")),
                        color = o.optInt("color", 0),
                    )
                )
            }
            TimetableSnapshot(week, list)
        } catch (_: Exception) {
            TimetableSnapshot(week, emptyList())
        }
    }

    private fun intList(arr: JSONArray?): List<Int> {
        if (arr == null) return emptyList()
        val out = ArrayList<Int>(arr.length())
        for (i in 0 until arr.length()) out.add(arr.optInt(i))
        return out
    }

    fun periodStartTime(period: Int): String? = PERIOD_START.getOrNull(period - 1)

    fun periodEndTime(period: Int): String? = PERIOD_END.getOrNull(period - 1)

    fun currentWeek(start: String): Int {        if (start.isBlank()) return 1
        val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.CHINA)
        val startDate = try {
            fmt.parse(start)
        } catch (_: Exception) {
            null
        } ?: return 1
        val today = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val days = ((today.timeInMillis - startDate.time) / 86_400_000L).toInt()
        return if (days < 0) 1 else days / 7 + 1
    }

    fun todayWeekday(): Int {
        val dow = Calendar.getInstance().get(Calendar.DAY_OF_WEEK)
        return (dow + 5) % 7 + 1
    }

    fun coursesOfDay(snapshot: TimetableSnapshot, weekday: Int): List<WCourse> =
        snapshot.courses
            .filter { it.weekday == weekday && (it.weeks.isEmpty() || it.weeks.contains(snapshot.week)) }
            .sortedBy { it.periods.firstOrNull() ?: 99 }

    // ---------------- 时间 ----------------

    private fun nowMinutes(): Int {
        val cal = Calendar.getInstance()
        return cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
    }

    private fun courseStartMin(c: WCourse): Int {
        val p = c.periods.minOrNull() ?: return 24 * 60
        return minutesOf(PERIOD_START.getOrNull(p - 1) ?: return 24 * 60)
    }

    private fun courseEndMin(c: WCourse): Int {
        val p = c.periods.maxOrNull() ?: return 0
        return minutesOf(PERIOD_END.getOrNull(p - 1) ?: return 0) + 1
    }

    private fun minutesOf(hm: String): Int {
        val parts = hm.split(":")
        if (parts.size != 2) return 0
        return (parts[0].toIntOrNull() ?: 0) * 60 + (parts[1].toIntOrNull() ?: 0)
    }

    private fun startTime(c: WCourse): String =
        PERIOD_START.getOrNull((c.periods.minOrNull() ?: 0) - 1) ?: ""

    private fun weekdayCn(d: Int): String =
        arrayOf("一", "二", "三", "四", "五", "六", "日")[(d - 1).coerceIn(0, 6)]

    private fun block(color: Int): Int =
        COLORS[((color % COLORS.size) + COLORS.size) % COLORS.size]
}

class TodayWidget2x2Provider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        TimetableWidgets.updateAll(context)
    }

    override fun onEnabled(context: Context) {
        TimetableWidgets.updateAll(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == TimetableWidgets.ACTION_REFRESH) {
            TimetableWidgets.updateAll(context)
        }
    }
}
