package com.hanson.trackr

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.AtomicFile
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import kotlinx.serialization.encodeToString
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.max

/** The lines on the map, one file per run. They stay on this phone and aren't part of the export. */
object Routes {
    private fun folder(context: Context) = File(context.filesDir, "routes")
    fun save(context: Context, id: String, points: List<RoutePoint>) {
        if (points.isNotEmpty()) runCatching { folder(context).mkdirs(); File(folder(context), "$id.json").writeText(json.encodeToString(points)) }
    }
    fun load(context: Context, id: String): List<RoutePoint> {
        if (id.startsWith("demo-")) return Demo.route
        return runCatching { json.decodeFromString<List<RoutePoint>>(File(folder(context), "$id.json").readText()) }.getOrDefault(emptyList())
    }
    fun delete(context: Context, id: String) { File(folder(context), "$id.json").delete() }
    fun deleteAll(context: Context) { folder(context).deleteRecursively() }
}

enum class Signal { Good, Searching, Weak, Off, NoSteps }

/** The run or walk that's going. [RunService] feeds it, and the screens watch it. */
object RunEngine {
    var live by mutableStateOf<LiveRun?>(null)
        private set
    var signal by mutableStateOf(Signal.Good)
    var showing by mutableStateOf(false)
    /** The one that just finished, shown until you close it. */
    var finished by mutableStateOf<RunLog?>(null)

    private lateinit var app: Context
    private var savedAt = 0L
    private val writer = Executors.newSingleThreadExecutor()
    private fun draft() = File(app.filesDir, "run-now.json")

    fun start(context: Context) {
        app = context.applicationContext
        val file = draft()
        val old = runCatching { json.decodeFromString<LiveRun>(AtomicFile(file).readFully().decodeToString()) }.getOrNull() ?: return
        // The app was closed in the middle of it. It waits, paused at the last moment it knew about.
        live = if (old.isPaused) old else old.copy(parts = old.parts.dropLast(1) + old.parts.last().let { it.copy(to = max(it.from, file.lastModified() / 1000.0 - 978_307_200.0)) })
    }

    fun missing(context: Context, treadmill: Boolean): List<String> =
        (if (treadmill) listOf(Manifest.permission.ACTIVITY_RECOGNITION) else listOf(Manifest.permission.ACCESS_FINE_LOCATION))
            .filter { ContextCompat.checkSelfPermission(context, it) != PackageManager.PERMISSION_GRANTED }

    fun begin(kind: RunKind, treadmill: Boolean) {
        if (live == null) { finished = null; live = LiveRun(kind = kind, treadmill = treadmill, parts = listOf(LiveRun.Part(Moment.now()))); listen() }
        showing = true
    }

    private fun listen() {
        signal = if (live?.treadmill == true) Signal.Good else Signal.Searching
        save(true)
        runCatching { ContextCompat.startForegroundService(app, Intent(app, RunService::class.java)) }
    }

    fun toggle() {
        val run = live ?: return
        if (run.isPaused) { live = run.copy(parts = run.parts + LiveRun.Part(Moment.now())); listen() } else pause()
        save(true)
    }

    private fun pause() {
        val run = live ?: return
        if (!run.isPaused) live = run.copy(parts = run.parts.dropLast(1) + run.parts.last().copy(to = Moment.now()))
        RunService.running?.paused()
    }

    private val kg get() = Store.data.weights.lastOrNull()?.kg ?: 75.0

    fun finish() {
        pause()
        val run = live ?: return
        val log = run.log(kg, Moment.now())
        Routes.save(app, log.id, run.points)
        Store.change {
            val learned = if (!run.treadmill && run.meters > 1000) settings.copy(androidStrides = settings.androidStrides.learn(run.kind, run.counted, run.meters, 0.3)) else settings
            copy(runs = runs + log, settings = learned)
        }
        finished = log
        clear()
    }

    fun discard() { clear(); showing = false }

    private fun clear() {
        live = null
        app.stopService(Intent(app, RunService::class.java))
        writer.execute { AtomicFile(draft()).delete() }
    }

    fun close() { showing = false; finished = null }

    fun moved(place: Location, next: RouteFilter.Next?) {
        val run = live ?: return
        if (run.treadmill || run.isPaused) return
        signal = if (!place.hasAccuracy() || place.accuracy > 30) Signal.Weak else Signal.Good
        if (next == null) return
        live = run.copy(points = run.points + RoutePoint(next.lat, next.lon, run.parts.size)).advance(run.meters + next.meters, run.seconds(Moment.now()))
        save()
    }

    /** New steps and the metres they came to since last time. */
    fun stepped(steps: Int, meters: Double) {
        val run = live ?: return
        val new = run.copy(steps = run.steps + steps, counted = run.counted + meters)
        live = if (run.treadmill) new.advance(new.counted * Store.data.settings.androidStrides.factor(run.kind), run.seconds(Moment.now())) else new
        save()
    }

    private fun save(force: Boolean = false) {
        val now = SystemClock.elapsedRealtime()
        if (!force && now - savedAt < 10_000) return
        savedAt = now
        val run = live ?: return
        writer.execute { AtomicFile(draft()).run { val out = startWrite(); runCatching { out.write(json.encodeToString(run).encodeToByteArray()) }.onSuccess { finishWrite(out) }.onFailure { failWrite(out) } } }
    }

    /** What the treadmill said. It fixes this run, and teaches the app your stride for the next one. */
    fun correct(log: RunLog, meters: Double) {
        if (meters <= 0) return
        Store.change {
            val old = runs.firstOrNull { it.id == log.id } ?: return@change this
            val new = old.corrected(meters).copy(calories = Runs.calories(meters, old.seconds, kg))
            copy(runs = runs.map { if (it.id == log.id) new else it },
                settings = if (old.counted == null) settings else settings.copy(androidStrides = settings.androidStrides.learn(old.kind, old.counted, meters, 0.6)))
        }
    }

    fun delete(log: RunLog) { Store.change { copy(runs = runs.filter { it.id != log.id }) }; Routes.delete(app, log.id) }
}

/** Keeps listening with the screen off: GPS outside, the step counter everywhere. */
class RunService : Service(), LocationListener, SensorEventListener {
    companion object {
        private const val CHANNEL = "run"
        private const val ID = 78
        var running: RunService? = null
            private set
    }

    private var awake: PowerManager.WakeLock? = null
    private var filter = RouteFilter()
    private var first = -1f
    private var given = 0
    private var stride: StepDistance? = null
    private var toldAt = 0L
    private var listening = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        running = this
        val run = RunEngine.live
        val shown = runCatching { ServiceCompat.startForeground(this, ID, notification(), type(run?.treadmill == true)) }.isSuccess
        if (run == null || !shown) { stopSelf(); return START_NOT_STICKY }
        if (intent?.action == "toggle") RunEngine.toggle()
        if (RunEngine.live?.isPaused == false && !listening) listen()
        tell(true)
        return START_NOT_STICKY
    }

    private fun has(permission: String) = ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    /** Only the kinds that were allowed may be asked for. */
    private fun type(treadmill: Boolean): Int {
        val steps = if (Build.VERSION.SDK_INT >= 34 && has(Manifest.permission.ACTIVITY_RECOGNITION)) ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH else 0
        return if (treadmill) steps else steps or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
    }

    @SuppressLint("MissingPermission", "WakelockTimeout")
    private fun listen() {
        val run = RunEngine.live ?: return
        listening = true
        filter = RouteFilter(); first = -1f; given = 0
        stride = StepDistance(Store.data.settings.body.cm, run.kind)
        awake = awake ?: getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "trackr:run")
        awake?.runCatching { if (!isHeld) acquire() }
        if (!run.treadmill) {
            val places = getSystemService(LocationManager::class.java)
            if (!places.isProviderEnabled(LocationManager.GPS_PROVIDER)) RunEngine.signal = Signal.Off
            runCatching { places.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, this, Looper.getMainLooper()) }
        }
        val sensors = getSystemService(SensorManager::class.java)
        val counter = sensors.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)?.takeIf { has(Manifest.permission.ACTIVITY_RECOGNITION) }
        val works = counter != null && sensors.registerListener(this, counter, SensorManager.SENSOR_DELAY_NORMAL, 0)
        if (!works && run.treadmill) RunEngine.signal = Signal.NoSteps
    }

    /** Stops listening but stays in the notifications, so it can be resumed from there. */
    fun paused() {
        listening = false
        getSystemService(LocationManager::class.java).removeUpdates(this)
        getSystemService(SensorManager::class.java).unregisterListener(this)
        awake?.runCatching { if (isHeld) release() }
        tell(true)
    }

    override fun onLocationChanged(place: Location) {
        // A place from before you pressed start doesn't count.
        val age = (SystemClock.elapsedRealtimeNanos() - place.elapsedRealtimeNanos) / 1e9
        if (age > 10) return
        RunEngine.moved(place, filter.add(place.latitude, place.longitude, if (place.hasAccuracy()) place.accuracy.toDouble() else 0.0, place.elapsedRealtimeNanos / 1e9))
        tell()
    }
    override fun onProviderDisabled(provider: String) { RunEngine.signal = Signal.Off }
    override fun onProviderEnabled(provider: String) { RunEngine.signal = Signal.Searching }
    @Deprecated("Phones on Android 10 still call it") override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

    override fun onSensorChanged(event: SensorEvent) {
        val total = event.values[0]
        // The counter runs from when the phone was switched on.
        if (first < 0) { first = total; return }
        val steps = (total - first).toInt()
        val stride = stride ?: return
        val before = stride.meters
        stride.add(steps, event.timestamp / 1e9)
        if (steps > given) RunEngine.stepped(steps - given, stride.meters - before)
        given = max(given, steps)
        tell()
    }
    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun tell(force: Boolean = false) {
        val now = SystemClock.elapsedRealtime()
        if (!force && now - toldAt < 3000) return
        toldAt = now
        if (RunEngine.live != null) getSystemService(NotificationManager::class.java).notify(ID, notification())
    }

    /** The clock in it runs by itself. */
    private fun notification(): android.app.Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel(CHANNEL, "Runs and walks", NotificationManager.IMPORTANCE_LOW))
        val run = RunEngine.live; val miles = Store.data.settings.miles
        val seconds = run?.seconds(Moment.now()) ?: 0.0
        val immutable = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val open = PendingIntent.getActivity(this, 5, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP).putExtra("open", "run"), immutable)
        val toggle = PendingIntent.getForegroundService(this, 6, Intent(this, RunService::class.java).setAction("toggle"), immutable)
        val paused = run?.isPaused == true
        return NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(if (run?.kind == RunKind.Walk) R.drawable.icon_walk else R.drawable.icon_run).setColor(0xFF6B4FBF.toInt())
            .setContentTitle("${Runs.distance(run?.meters ?: 0.0, miles)} ${Runs.unit(miles)}")
            .setContentText(if (paused) "Paused at ${Runs.time(seconds)}" else "${Runs.paceText(Runs.pace(run?.meters ?: 0.0, seconds, miles))} /${Runs.unit(miles)}")
            .setUsesChronometer(!paused).setShowWhen(!paused).setWhen(System.currentTimeMillis() - (seconds * 1000).toLong())
            .setOngoing(true).setOnlyAlertOnce(true).setSilent(true).setCategory(NotificationCompat.CATEGORY_WORKOUT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC).setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(open).addAction(0, if (paused) "Resume" else "Pause", toggle).build()
    }

    override fun onDestroy() {
        getSystemService(LocationManager::class.java).removeUpdates(this)
        getSystemService(SensorManager::class.java).unregisterListener(this)
        awake?.runCatching { if (isHeld) release() }
        running = null
        super.onDestroy()
    }
}
