package com.hanson.trackr

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import java.time.LocalDateTime

/** Rings like an alarm clock: the phone's own alarm sound, at alarm volume, until you stop it. */
class AlarmService : Service() {
    companion object {
        private const val CHANNEL = "alarms"
        private const val ID = 77
        /** What's ringing now, or null. The full-screen alarm watches it. */
        var ringing by mutableStateOf<Reminder?>(null)
            private set

        fun ring(context: Context, id: String, title: String, text: String) {
            val intent = Intent(context, AlarmService::class.java).putExtra("id", id).putExtra("title", title).putExtra("text", text)
            // Some phones refuse. A normal notification is better than nothing.
            runCatching { ContextCompat.startForegroundService(context, intent) }
                .onFailure { Reminders.show(context, Reminder(LocalDateTime.now(), id, title, text)) }
        }
        fun stop(context: Context) { context.stopService(Intent(context, AlarmService::class.java)) }
    }

    private var player: MediaPlayer? = null
    private var awake: PowerManager.WakeLock? = null
    private val main = Handler(Looper.getMainLooper())
    private val giveUp = Runnable {
        ringing?.let { Reminders.show(this, it.copy(text = "It rang for five minutes. ${it.text}".trim())) }
        stopSelf()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val old = ringing
        when (intent?.action) {
            "stop" -> { stopSelf(); return START_NOT_STICKY }
            "snooze" -> { old?.let { Reminders.snooze(this, it.id, it.title, it.text) }; stopSelf(); return START_NOT_STICKY }
        }
        val title = intent?.getStringExtra("title").orEmpty()
        // Two at the same minute ring as one, with both names.
        val now = Reminder(LocalDateTime.now(), intent?.getStringExtra("id").orEmpty(), if (old != null && old.title != title) "${old.title}, $title" else title, intent?.getStringExtra("text").orEmpty())
        ringing = now
        val type = if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED else 0
        runCatching { ServiceCompat.startForeground(this, ID, notification(now), type) }.onFailure {
            Reminders.show(this, now); stopSelf(); return START_NOT_STICKY
        }
        if (old == null) start()
        main.removeCallbacks(giveUp)
        main.postDelayed(giveUp, 5 * 60_000L)
        return START_NOT_STICKY
    }

    private fun notification(now: Reminder): android.app.Notification {
        val manager = getSystemService(NotificationManager::class.java)
        // The sound comes from here instead, so it can go on ringing.
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Alarms", NotificationManager.IMPORTANCE_HIGH).apply { setSound(null, null); setBypassDnd(true) })
        val immutable = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        fun button(action: String, code: Int) = PendingIntent.getService(this, code, Intent(this, AlarmService::class.java).setAction(action), immutable)
        val screen = PendingIntent.getActivity(this, 3, Intent(this, AlarmActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION), immutable)
        return NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.icon_alarm).setColor(0xFF6B4FBF.toInt())
            .setContentTitle(now.title).setContentText(now.text.ifEmpty { null })
            .setPriority(NotificationCompat.PRIORITY_MAX).setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC).setOngoing(true)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(screen).setFullScreenIntent(screen, true)
            .addAction(0, "Snooze", button("snooze", 1)).addAction(0, "Stop", button("stop", 2))
            .build()
    }

    @SuppressLint("WakelockTimeout")
    private fun start() {
        awake = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "trackr:alarm").apply { acquire(6 * 60_000L) }
        val sound = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        for (kind in listOf(RingtoneManager.TYPE_ALARM, RingtoneManager.TYPE_RINGTONE, RingtoneManager.TYPE_NOTIFICATION)) {
            val uri = RingtoneManager.getActualDefaultRingtoneUri(this, kind) ?: continue
            player = runCatching { MediaPlayer().apply { setAudioAttributes(sound); setDataSource(this@AlarmService, uri); isLooping = true; prepare(); start() } }.getOrNull()
            if (player != null) break
        }
        val pattern = VibrationEffect.createWaveform(longArrayOf(0, 700, 500), 0)
        if (Build.VERSION.SDK_INT >= 33) vibrator().vibrate(pattern, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
        else @Suppress("DEPRECATION") vibrator().vibrate(pattern, sound)
    }

    private fun vibrator(): Vibrator = if (Build.VERSION.SDK_INT >= 31) getSystemService(VibratorManager::class.java).defaultVibrator
        else @Suppress("DEPRECATION") getSystemService(Vibrator::class.java)

    override fun onDestroy() {
        main.removeCallbacks(giveUp)
        player?.runCatching { stop(); release() }
        player = null
        vibrator().cancel()
        awake?.runCatching { if (isHeld) release() }
        ringing = null
        super.onDestroy()
    }
}

/** The alarm itself, over the lock screen. */
class AlarmActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setShowWhenLocked(true); setTurnScreenOn(true)
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        enableEdgeToEdge()
        setContent {
            val theme = Theme.of(Store.data.settings.theme, Store.data.settings.isDark(isSystemInDarkTheme()))
            val now = AlarmService.ringing
            var shown by remember { mutableStateOf(now) }
            LaunchedEffect(now) { if (now == null) finish() else shown = now }
            Themed(theme) {
                CompositionLocalProvider(Local24h provides android.text.format.DateFormat.is24HourFormat(this)) {
                    Column(Modifier.fillMaxSize().background(theme.background).systemBarsPadding().padding(28.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Spacer(Modifier.weight(1f))
                        Icon("alarm", 64.dp, theme.ink)
                        Spacer(Modifier.height(20.dp))
                        T(timeText(LocalDateTime.now().run { hour * 60 + minute }), Type.big.copy(fontSize = 56.sp, lineHeight = 62.sp))
                        Spacer(Modifier.height(14.dp))
                        T(shown?.title.orEmpty(), Type.big, align = TextAlign.Center)
                        if (!shown?.text.isNullOrEmpty()) T(shown?.text.orEmpty(), color = theme.secondary, align = TextAlign.Center, modifier = Modifier.padding(top = 6.dp))
                        Spacer(Modifier.weight(1f))
                        FlatButton("Snooze for 5 minutes", Modifier.fillMaxWidth(), quiet = true, height = 56.dp) {
                            startService(Intent(this@AlarmActivity, AlarmService::class.java).setAction("snooze"))
                        }
                        Spacer(Modifier.height(12.dp))
                        FlatButton("Stop", Modifier.fillMaxWidth(), height = 64.dp) { AlarmService.stop(this@AlarmActivity) }
                    }
                }
            }
        }
    }
}
