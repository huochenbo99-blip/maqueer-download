package com.hcb.henau_app.widget

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import com.hcb.henau_app.MainActivity
import com.hcb.henau_app.R

class ClassReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ClassReminderScheduler.ACTION_REMIND -> showNotification(context, intent)
            ExamReminderScheduler.ACTION_EXAM_REMIND -> showExamNotification(context, intent)
            ClassReminderScheduler.ACTION_RESCHEDULE,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                ClassReminderScheduler.schedule(context)
                ExamReminderScheduler.reschedule(context)
            }
        }
    }

    private fun showNotification(context: Context, intent: Intent) {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureChannel(context)
        val course = intent.getStringExtra("course").orEmpty()
        val location = intent.getStringExtra("location").orEmpty()
        val start = intent.getStringExtra("start").orEmpty()
        val periods = intent.getStringExtra("periods").orEmpty()
        val lead = intent.getIntExtra("lead", 30)
        val place = location.ifBlank { "教室未填写" }
        val title = when {
            lead <= 0 -> "上课时间到了"
            lead < 60 -> "还有 $lead 分钟上课"
            lead % 60 == 0 -> "还有 ${lead / 60} 小时上课"
            else -> "还有 ${lead / 60} 小时 ${lead % 60} 分钟上课"
        }
        val leadLine = if (lead <= 0) "现在开始上课" else "距离上课还有 ${leadText(lead)}"

        val open = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val contentIntent = PendingIntent.getActivity(
            context,
            0,
            open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            Notification.Builder(context)
        }
        builder
            .setSmallIcon(R.drawable.ic_stat_class)
            .setContentTitle(title)
            .setContentText("$course · $place · $start")
            .setStyle(
                Notification.BigTextStyle().bigText(
                    "$course\n地点：$place\n时间：$start（$periods）\n$leadLine"
                )
            )
            .setAutoCancel(true)
            .setPriority(Notification.PRIORITY_HIGH)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setWhen(System.currentTimeMillis())
            .setContentIntent(contentIntent)

        val id = intent.getIntExtra("alarm_id", (System.currentTimeMillis() and 0x7FFFFFFF).toInt())
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        try {
            manager.notify(id, builder.build())
        } catch (_: SecurityException) {
        }
    }

    private fun showExamNotification(context: Context, intent: Intent) {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureExamChannel(context)
        val name = intent.getStringExtra("exam_name").orEmpty()
        val location = intent.getStringExtra("location").orEmpty()
        val seat = intent.getStringExtra("seat").orEmpty()
        val round = intent.getStringExtra("round").orEmpty()
        val dateText = intent.getStringExtra("date_text").orEmpty()
        val lead = intent.getIntExtra("lead", 120)
        val place = location.ifBlank { "地点未填写" }

        val title = when {
            lead <= 0 -> "考试即将开始"
            lead >= 1440 -> "还有 ${lead / 1440} 天考试"
            lead < 60 -> "还有 $lead 分钟考试"
            lead % 60 == 0 -> "还有 ${lead / 60} 小时考试"
            else -> "还有 ${lead / 60} 小时 ${lead % 60} 分钟考试"
        }
        val leadLine = if (lead <= 0) "考试即将开始" else "距离考试还有 ${leadText(lead)}"

        val open = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val contentIntent = PendingIntent.getActivity(
            context,
            1,
            open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, EXAM_CHANNEL_ID)
        } else {
            Notification.Builder(context)
        }
        builder
            .setSmallIcon(R.drawable.ic_stat_class)
            .setContentTitle(title)
            .setContentText("$name · $place")
            .setStyle(
                Notification.BigTextStyle().bigText(
                    "$name\n时间：$dateText\n地点：$place\n" +
                        (if (seat.isNotBlank()) "座位：$seat\n" else "") +
                        (if (round.isNotBlank()) "$round\n" else "") +
                        leadLine
                )
            )
            .setAutoCancel(true)
            .setPriority(Notification.PRIORITY_HIGH)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setWhen(System.currentTimeMillis())
            .setContentIntent(contentIntent)

        val raw = intent.getIntExtra("alarm_id", (System.currentTimeMillis() and 0x7FFFFFFF).toInt())
        val id = 0x40000000 or (raw and 0x0FFFFFFF)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        try {
            manager.notify(id, builder.build())
        } catch (_: SecurityException) {
        }
    }

    companion object {
        const val CHANNEL_ID = "class_reminders"
        const val EXAM_CHANNEL_ID = "exam_reminders"

        fun leadText(minutes: Int): String {
            val h = minutes / 60
            val m = minutes % 60
            return when {
                h == 0 -> "$m 分钟"
                m == 0 -> "$h 小时"
                else -> "$h 小时 $m 分钟"
            }
        }

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL_ID) != null) return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "上课提醒",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "按设置的提前时间在上课前提醒"
                enableVibration(true)
            }
            manager.createNotificationChannel(channel)
        }

        fun ensureExamChannel(context: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(EXAM_CHANNEL_ID) != null) return
            val channel = NotificationChannel(
                EXAM_CHANNEL_ID,
                "考试提醒",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "按设置的提前时间在考试前提醒"
                enableVibration(true)
            }
            manager.createNotificationChannel(channel)
        }
    }
}
