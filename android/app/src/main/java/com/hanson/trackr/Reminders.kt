package com.hanson.trackr

import android.Manifest
import android.annotation.SuppressLint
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
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import kotlinx.serialization.encodeToString
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.concurrent.Executors

/**
 * Reminders come from alarms on the phone itself, so they work offline.
 * Each one has its own alarm, of the kind alarm clocks use. Phones hold back the ordinary kind to save battery,
 * often to the next five minutes, and one that's late mustn't hold up the rest.
 */
object Reminders {
    private const val CHANNEL = "reminders"
    /** How many are set ahead. Opening the app, or one going off, tops them up. */
    private const val AHEAD = 40
    private const val LATE_HOURS = 6L

    fun allowed(context: Context) = Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    /** Whether the phone may put Trackr to sleep to save battery. */
    fun held(context: Context) = !context.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(context.packageName)

    private fun saved(context: Context) = context.getSharedPreferences("reminders", Context.MODE_PRIVATE)
    private fun millis(at: LocalDateTime) = at.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

    /** What was set last time, as "id" to when. */
    private fun set(context: Context): Map<String, String> =
        saved(context).getString("set", null)?.let { runCatching { json.decodeFromString<Map<String, String>>(it) }.getOrNull() }.orEmpty()

    private val worker = Executors.newSingleThreadExecutor()

    /** The same as [refresh], off the thread that draws the screen, because setting forty alarms takes a moment. */
    fun soon(context: Context) {
        val app = context.applicationContext
        worker.execute { runCatching { refresh(app) }.onFailure { Log.e("Trackr", "Reminders weren't set", it) } }
    }

    /**
     * Shows what has come due and sets what's next. It runs when an alarm goes off, when the app opens, after every change, and after a restart,
     * so nothing is lost if the phone drops an alarm. Something added with a time that's already past was never set, so it stays quiet.
     */
    @Synchronized fun refresh(context: Context) {
        val now = LocalDateTime.now()
        for ((id, text) in set(context)) {
            val at = LocalDateTime.parse(text)
            if (at > now || at < now.minusHours(LATE_HOURS)) continue
            // Checked again, in case it was ticked, moved or deleted since.
            val due = Store.data.reminders(at.toLocalDate().minusDays(1), at.toLocalDate().plusDays(1)).firstOrNull { it.id == id && it.at <= now } ?: continue
            if (due.alarm) AlarmService.ring(context, due.id, due.title, due.text) else show(context, due)
        }
        val next = Store.data.upcoming(now, AHEAD)
        val alarms = context.getSystemService(AlarmManager::class.java)
        for (slot in 0 until AHEAD) {
            val one = next.getOrNull(slot)
            if (one == null) alarms.cancel(intent(context, slot)) else wake(context, slot, millis(one.at), quiet = one.id.startsWith("plan-"))
        }
        saved(context).edit().remove("until").putString("set", json.encodeToString(next.associate { it.id to it.at.toString() })).apply()
    }

    private fun intent(context: Context, slot: Int, action: String = "remind", extras: Intent.() -> Unit = {}) = PendingIntent.getBroadcast(context, slot,
        Intent(context, ReminderReceiver::class.java).setAction(action).apply(extras), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    /** An alarm-clock alarm goes off on the minute whatever the battery settings. It shows a small clock at the top of the screen, so the 5 AM one skips it. */
    @SuppressLint("MissingPermission")
    private fun wake(context: Context, slot: Int, at: Long, quiet: Boolean = false, action: String = "remind", extras: Intent.() -> Unit = {}) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val operation = intent(context, slot, action, extras)
        if (Build.VERSION.SDK_INT >= 31 && !alarms.canScheduleExactAlarms()) return alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation)
        if (quiet) return alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation)
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        alarms.setAlarmClock(AlarmManager.AlarmClockInfo(at, open), operation)
    }

    // One-off ones that aren't in your data

    fun test(context: Context) = wake(context, 900, System.currentTimeMillis() + 60_000, action = "test")
    fun rest(context: Context, seconds: Int) = wake(context, 901, System.currentTimeMillis() + seconds * 1000L, action = "rest")
    fun cancelRest(context: Context) {
        context.getSystemService(AlarmManager::class.java).cancel(intent(context, 901, "rest"))
        context.getSystemService(NotificationManager::class.java).cancel("rest", 1)
    }
    fun snooze(context: Context, id: String, title: String, text: String) =
        wake(context, 902, System.currentTimeMillis() + 5 * 60_000, action = "snooze") { putExtra("id", id); putExtra("title", title); putExtra("text", text) }

    fun show(context: Context, reminder: Reminder) {
        if (!allowed(context)) return
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Reminders", NotificationManager.IMPORTANCE_HIGH))
        val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("open", if (reminder.id.startsWith("plan-")) "plan" else if (reminder.id == "rest") "workout" else "today")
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
    override fun onReceive(context: Context, intent: Intent) {
        val now = LocalDateTime.now()
        when (intent.action) {
            "test" -> Reminders.show(context, Reminder(now, "test", "Reminders work", "This one came right on time."))
            "rest" -> Reminders.show(context, Reminder(now, "rest", "Rest is over", "Time for your next set."))
            "snooze" -> AlarmService.ring(context, intent.getStringExtra("id").orEmpty(), intent.getStringExtra("title").orEmpty(), intent.getStringExtra("text").orEmpty())
            else -> Reminders.refresh(context)
        }
    }
}

class TrackrApp : Application() {
    override fun onCreate() {
        super.onCreate()
        Store.start(this)
        Library.context = this
        RunEngine.start(this)
    }
}
