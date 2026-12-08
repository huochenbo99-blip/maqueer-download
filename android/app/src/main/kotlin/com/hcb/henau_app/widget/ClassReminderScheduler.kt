package com.hcb.henau_app.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/** 课前 30/15 分钟提醒的调度器。数据直接读 Flutter 写入的 SharedPreferences。 */
object ClassReminderScheduler {
    const val ACTION_REMIND = "com.hcb.henau_app.CLASS_REMIND"
    const val ACTION_RESCHEDULE = "com.hcb.henau_app.CLASS_RESCHEDULE"

    private const val FLUTTER_PREFS = "FlutterSharedPreferences"
    private const val NATIVE_PREFS = "class_reminder"
    private const val KEY_ALARM_IDS = "alarm_ids"
    private const val HORIZON_DAYS = 14
    private const val DAILY_REQUEST = 424242

    fun schedule(context: Context) {
        val prefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
        val enabled = prefs.getBoolean("flutter.class_reminder_enabled", false)
        val lead = prefs.getInt("flutter.class_reminder_lead_minutes", 30).coerceIn(0, 120)
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        cancelAll(context, manager)
        scheduleDaily(context, manager)
        if (!enabled) return

        val snapshot = TimetableWidgets.load(context)
        if (snapshot.courses.isEmpty()) return
        val startDate = parseDate(prefs.getString("flutter.jw_calendar_start", "") ?: "")
        val now = System.currentTimeMillis()
        val ids = mutableSetOf<String>()

        val base = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        for (offset in 0 until HORIZON_DAYS) {
            val day = (base.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, offset) }
            val weekday = ((day.get(Calendar.DAY_OF_WEEK) + 5) % 7) + 1
            val week = weekOf(day, startDate)
            val courses = snapshot.courses
                .filter { it.weekday == weekday && (it.weeks.isEmpty() || it.weeks.contains(week)) }
                .sortedBy { it.periods.firstOrNull() ?: 99 }

            // 同一门课同一天有两节或三节时，只在第一节前提醒一次。
            val seen = mutableSetOf<String>()
            for (c in courses) {
                if (!seen.add(c.name)) continue
                val first = c.periods.firstOrNull() ?: continue
                val startHm = TimetableWidgets.periodStartTime(first) ?: continue
                val parts = startHm.split(":")
                val hour = parts.getOrNull(0)?.toIntOrNull() ?: continue
                val minute = parts.getOrNull(1)?.toIntOrNull() ?: continue
                val classStart = (day.clone() as Calendar).apply {
                    set(Calendar.HOUR_OF_DAY, hour)
                    set(Calendar.MINUTE, minute)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis

                val trigger = classStart - lead * 60_000L
                if (trigger <= now + 10_000L) continue
                val id = alarmId(day, c.name, first, lead)
                val intent = Intent(context, ClassReminderReceiver::class.java).apply {
                    action = ACTION_REMIND
                    putExtra("course", c.name)
                    putExtra("location", c.location)
                    putExtra("lead", lead)
                    putExtra("start", startHm)
                    putExtra("periods", periodText(c))
                    putExtra("alarm_id", id)
                }
                val pi = PendingIntent.getBroadcast(
                    context,
                    id,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                setAlarm(manager, trigger, pi)
                ids.add(id.toString())
            }
        }
        context.getSharedPreferences(NATIVE_PREFS, Context.MODE_PRIVATE).edit()
            .putStringSet(KEY_ALARM_IDS, ids)
            .apply()
    }

    private fun setAlarm(manager: AlarmManager, trigger: Long, pi: PendingIntent) {
        try {
            val exact = Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()
            if (exact) {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, pi)
            } else {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, pi)
            }
        } catch (_: SecurityException) {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, pi)
        }
    }

    private fun scheduleDaily(context: Context, manager: AlarmManager) {
        val intent = Intent(context, ClassReminderReceiver::class.java).setAction(ACTION_RESCHEDULE)
        val pi = PendingIntent.getBroadcast(
            context,
            DAILY_REQUEST,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val next = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 10)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        manager.setInexactRepeating(
            AlarmManager.RTC_WAKEUP,
            next.timeInMillis,
            AlarmManager.INTERVAL_DAY,
            pi,
        )
    }

    private fun cancelAll(context: Context, manager: AlarmManager) {
        val stored = context.getSharedPreferences(NATIVE_PREFS, Context.MODE_PRIVATE)
            .getStringSet(KEY_ALARM_IDS, emptySet()) ?: emptySet()
        val bare = Intent(context, ClassReminderReceiver::class.java).setAction(ACTION_REMIND)
        for (raw in stored) {
            val id = raw.toIntOrNull() ?: continue
            val pi = PendingIntent.getBroadcast(
                context,
                id,
                bare,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
            if (pi != null) {
                manager.cancel(pi)
                pi.cancel()
            }
        }
        context.getSharedPreferences(NATIVE_PREFS, Context.MODE_PRIVATE).edit()
            .remove(KEY_ALARM_IDS)
            .apply()
    }

    private fun parseDate(raw: String): Date? =
        if (raw.isBlank()) null else try {
            SimpleDateFormat("yyyy-MM-dd", Locale.CHINA).parse(raw)
        } catch (_: Exception) {
            null
        }

    private fun weekOf(day: Calendar, start: Date?): Int {
        if (start == null) return 1
        val a = (day.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val b = (Calendar.getInstance().apply { time = start }).let {
            it.set(Calendar.HOUR_OF_DAY, 0)
            it.set(Calendar.MINUTE, 0)
            it.set(Calendar.SECOND, 0)
            it.set(Calendar.MILLISECOND, 0)
            it.timeInMillis
        }
        val days = ((a - b) / 86_400_000L).toInt()
        return if (days < 0) 1 else days / 7 + 1
    }

    private fun periodText(c: WCourse): String {
        val first = c.periods.firstOrNull() ?: return ""
        val last = c.periods.lastOrNull() ?: first
        return if (first == last) "第${first}节" else "第$first-$last 节"
    }

    private fun alarmId(day: Calendar, name: String, first: Int, lead: Int): Int {
        val date = SimpleDateFormat("yyyyMMdd", Locale.CHINA).format(day.time)
        val raw = "$date|$name|$first|$lead".hashCode() and 0x7FFFFFFF
        return if (raw == DAILY_REQUEST) raw + 1 else raw
    }
}
