package com.hcb.henau_app.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray

/**
 * 考试提醒调度器。
 *
 * Flutter 侧每次刷新考试或修改提醒设置后，把即将到来的考试（含提前分钟数）
 * 以 JSON 数组下发过来；这里负责排系统闹钟，并把快照存到原生 SharedPreferences，
 * 以便重启/换时区后自动恢复。
 */
object ExamReminderScheduler {
    const val ACTION_EXAM_REMIND = "com.hcb.henau_app.EXAM_REMIND"

    private const val NATIVE_PREFS = "exam_reminder"
    private const val KEY_ALARM_IDS = "alarm_ids"
    private const val KEY_SNAPSHOT = "snapshot"

    fun schedule(context: Context, json: String) {
        prefs(context).edit().putString(KEY_SNAPSHOT, json).apply()
        scheduleFromSnapshot(context, json)
    }

    fun reschedule(context: Context) {
        val json = prefs(context).getString(KEY_SNAPSHOT, "[]") ?: "[]"
        scheduleFromSnapshot(context, json)
    }

    private fun scheduleFromSnapshot(context: Context, json: String) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        cancelAll(context, manager)

        val now = System.currentTimeMillis()
        val ids = mutableSetOf<String>()
        val arr = try {
            JSONArray(json)
        } catch (_: Exception) {
            JSONArray()
        }
        for (i in 0 until arr.length()) {
            val o = try {
                arr.getJSONObject(i)
            } catch (_: Exception) {
                continue
            }
            val id = o.optString("id")
            val startAt = o.optLong("startAt")
            val lead = o.optInt("lead", 120)
            if (id.isBlank() || startAt <= 0L) continue
            val trigger = startAt - lead * 60_000L
            if (trigger <= now + 10_000L) continue

            val requestCode = id.hashCode() and 0x7FFFFFFF
            val intent = Intent(context, ClassReminderReceiver::class.java).apply {
                action = ACTION_EXAM_REMIND
                putExtra("exam_name", o.optString("name"))
                putExtra("location", o.optString("location"))
                putExtra("seat", o.optString("seat"))
                putExtra("round", o.optString("round"))
                putExtra("date_text", o.optString("dateText"))
                putExtra("lead", lead)
                putExtra("alarm_id", requestCode)
            }
            val pi = PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            setAlarm(manager, trigger, pi)
            ids.add(requestCode.toString())
        }
        prefs(context).edit().putStringSet(KEY_ALARM_IDS, ids).apply()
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

    private fun cancelAll(context: Context, manager: AlarmManager) {
        val stored = prefs(context).getStringSet(KEY_ALARM_IDS, emptySet()) ?: emptySet()
        val bare = Intent(context, ClassReminderReceiver::class.java).setAction(ACTION_EXAM_REMIND)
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
        prefs(context).edit().remove(KEY_ALARM_IDS).apply()
    }

    private fun prefs(context: Context) =
        context.getSharedPreferences(NATIVE_PREFS, Context.MODE_PRIVATE)
}
