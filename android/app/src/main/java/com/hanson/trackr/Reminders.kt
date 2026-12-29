package com.hanson.trackr

import android.Manifest
import android.app.AlarmManager
import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.time.LocalDateTime
import java.time.ZoneId

/**
 * Reminders come from an alarm on the phone itself, so they work offline.
 * Only the next one is ever set. When it goes off, it shows what's due and sets the one after.
 */
object Reminders {
    private const val CHANNEL = "reminders"

    fun allowed(context: Context) = Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun saved(context: Context) = context.getSharedPreferences("reminders", Context.MODE_PRIVATE)
    private fun mark(context: Context, time: LocalDateTime) = saved(context).edit().putString("until", time.toString()).apply()

    /** After a change in the app. What's already past stays quiet. */
    fun refresh(context: Context) {
        val now = LocalDateTime.now()
        mark(context, now)
        setNext(context, now)
    }

    /** From the alarm, or after a restart. */
    fun fire(context: Context) {
        val now = LocalDateTime.now()
        val last = saved(context).getString("until", null)?.let { runCatching { LocalDateTime.parse(it) }.getOrNull() } ?: now
        // If the phone was off for long, only the last few hours still matter.
        val from = maxOf(last, now.minusHours(6))
        if (from < now) Store.data.due(from, now).forEach { show(context, it) }
        mark(context, now)
        setNext(context, now)
    }

    private fun setNext(context: Context, now: LocalDateTime) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = PendingIntent.getBroadcast(context, 1, Intent(context, ReminderReceiver::class.java).setAction("remind"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val next = Store.data.nextReminder(now)
        if (next == null) { alarms.cancel(intent); return }
        val time = next.at.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, intent)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, intent)
        }
    }

    private fun show(context: Context, reminder: Reminder) {
        if (!allowed(context)) return
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Reminders", NotificationManager.IMPORTANCE_HIGH))
        val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("open", if (reminder.id.startsWith("plan-")) "plan" else "today")
        manager.notify(reminder.id, 1, NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.icon_today)
            .setColor(0xFF6B4FBF.toInt())
            .setContentTitle(reminder.title)
            .setContentText(reminder.text.ifEmpty { null })
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(PendingIntent.getActivity(context, reminder.id.hashCode(), open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            .build())
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Reminders.fire(context)
}

class TrackrApp : Application() {
    override fun onCreate() {
        super.onCreate()
        Store.start(this)
    }
}
