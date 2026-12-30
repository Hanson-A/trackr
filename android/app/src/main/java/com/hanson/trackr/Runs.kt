package com.hanson.trackr

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

// Runs and walks: what's kept, and the maths. The same as in the iPhone app, and none of it touches the GPS.

@Serializable
enum class RunKind(val label: String, val icon: String) { @SerialName("run") Run("Run", "run"), @SerialName("walk") Walk("Walk", "walk") }

/** A finished run or walk. The map isn't in here: routes have their own files, so they never end up in an export. */
@Serializable
data class RunLog(
    val id: String = newId(),
    val kind: RunKind = RunKind.Run,
    val start: Double,
    val end: Double,
    /** Time spent moving, without the pauses. */
    val seconds: Double = 0.0,
    val meters: Double = 0.0,
    val steps: Int = 0,
    val calories: Int = 0,
    val treadmill: Boolean = false,
    /** Seconds in when each 100 metres was reached. Kilometres and miles are both worked out from it. */
    val hundreds: List<Double> = emptyList(),
    /** Treadmill only: what the phone counted before anything was corrected. */
    val counted: Double? = null,
) {
    data class Split(val number: Int, val meters: Double, val seconds: Double)

    val began: LocalDateTime get() = LocalDateTime.ofInstant(Instant.ofEpochMilli(((start + 978_307_200.0) * 1000).toLong()), ZoneId.systemDefault())
    val day: String get() = Day.key(began.toLocalDate())
    val name: String get() {
        val hour = began.hour
        return (if (hour < 5) "Night" else if (hour < 12) "Morning" else if (hour < 17) "Afternoon" else if (hour < 21) "Evening" else "Night") + " " + kind.label.lowercase()
    }
    fun pace(miles: Boolean) = Runs.pace(meters, seconds, miles)

    /** How far in, in seconds, a distance was reached. */
    fun time(distance: Double): Double {
        if (distance <= 0) return 0.0
        val i = (distance / 100).toInt()
        val before = if (i == 0) 0.0 to 0.0 else if (i <= hundreds.size) i * 100.0 to hundreds[i - 1] else hundreds.size * 100.0 to (hundreds.lastOrNull() ?: 0.0)
        val after = if (i < hundreds.size) (i + 1) * 100.0 to hundreds[i] else meters to seconds
        if (after.first <= before.first) return after.second
        return before.second + (after.second - before.second) * min(1.0, (distance - before.first) / (after.first - before.first))
    }

    /** Each kilometre or mile, with whatever was left over at the end. */
    fun splits(miles: Boolean): List<Split> {
        val unit = if (miles) Runs.MILE else 1000.0
        val out = mutableListOf<Split>()
        var from = 0.0
        for (n in 1..(meters / unit).toInt() + 1) {
            val to = min(meters, n * unit)
            val long = to - (n - 1) * unit
            if (long <= 20) break
            val t = if (to == meters) seconds else time(to)
            out += Split(n, long, t - from)
            from = t
        }
        return out
    }

    /** The same run at a corrected distance, with the pace changes kept where they were. */
    fun corrected(new: Double): RunLog =
        if (meters <= 0 || new <= 0) this
        else copy(meters = new, hundreds = (1..(new / 100).toInt()).map { (time(it * 100 * meters / new) * 10).roundToInt() / 10.0 })
}

/** [part] goes up after each pause, so the line isn't drawn across it. */
@Serializable
data class RoutePoint(val lat: Double, val lon: Double, val part: Int)

object Runs {
    const val MILE = 1609.344

    fun distance(meters: Double, miles: Boolean): String = String.format(Locale.US, "%.2f", meters / (if (miles) MILE else 1000.0))
    fun unit(miles: Boolean) = if (miles) "mi" else "km"

    /** Seconds for one kilometre or mile, or null when it's too short to say. */
    fun pace(meters: Double, seconds: Double, miles: Boolean): Double? {
        if (meters < 20 || seconds <= 0) return null
        return (seconds / meters * (if (miles) MILE else 1000.0)).takeIf { it < 6000 }
    }
    /** 12:19 */
    fun paceText(seconds: Double?): String = if (seconds == null) "--:--" else seconds.roundToInt().let { String.format(Locale.US, "%d:%02d", it / 60, it % 60) }
    /** 1:24:44, or 5:02 */
    fun time(seconds: Double): String {
        val s = max(0, seconds.toInt())
        return if (s >= 3600) String.format(Locale.US, "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) else String.format(Locale.US, "%d:%02d", s / 60, s % 60)
    }

    /** The ACSM's walking and running equations on flat ground. A fast walk is worked out as a run, which is what it costs. */
    fun calories(meters: Double, seconds: Double, kg: Double): Int {
        if (seconds <= 0) return 0
        val speed = meters / seconds * 60
        val oxygen = 3.5 + speed * (if (speed > 120) 0.2 else 0.1)
        return (oxygen / 1000 * kg * 5 * seconds / 60).roundToInt()
    }

    /** Metres between two places. Flat maths is right to the centimetre over the few metres between points. */
    fun apart(aLat: Double, aLon: Double, bLat: Double, bLon: Double): Double {
        val k = 111_194.93
        val y = (bLat - aLat) * k; val x = (bLon - aLon) * k * cos((aLat + bLat) / 2 * PI / 180)
        return sqrt(x * x + y * y)
    }
    fun apart(a: RoutePoint, b: RoutePoint) = apart(a.lat, a.lon, b.lat, b.lon)

    /** Leaves off both ends, so a shared map doesn't show a front door. */
    fun hidingEnds(points: List<RoutePoint>, wanted: Double = 200.0): List<RoutePoint> {
        if (points.size < 3) return emptyList()
        val far = points.zipWithNext { a, b -> if (a.part == b.part) apart(a, b) else 0.0 }.runningFold(0.0) { sum, step -> sum + step }
        val total = far.last(); val cut = min(wanted, total * 0.2)
        val out = mutableListOf<RoutePoint>()
        var part = 0; var joined = false
        // Anywhere near the start or finish goes, even if the route only passes by. What's left isn't joined up across the gap.
        points.forEachIndexed { i, p ->
            if (far[i] < cut || far[i] > total - cut || apart(p, points.first()) < cut * 0.6 || apart(p, points.last()) < cut * 0.6) { joined = false; return@forEachIndexed }
            if (!joined || p.part != points[i - 1].part) part++
            joined = true
            out += p.copy(part = part)
        }
        return out
    }

    /** The separate stretches of the line. */
    fun parts(points: List<RoutePoint>): List<List<RoutePoint>> {
        val out = mutableListOf<MutableList<RoutePoint>>()
        for (p in points) if (out.lastOrNull()?.last()?.part == p.part) out.last() += p else out += mutableListOf(p)
        return out.filter { it.size > 1 }
    }
}

/** Turns the phone's jumpy positions into a steady line. Standing still adds nothing, and wild jumps are thrown out. */
class RouteFilter {
    data class Next(val lat: Double, val lon: Double, val meters: Double)
    private var lat = 0.0; private var lon = 0.0; private var variance = -1.0; private var time = 0.0
    private var from: Triple<Double, Double, Double>? = null
    private var odd = 0

    /** Gives the next point on the line and the metres it added, or null when there's nothing worth adding. */
    fun add(newLat: Double, newLon: Double, accuracy: Double, now: Double): Next? {
        if (accuracy <= 0 || accuracy > 30) return null
        val error = max(accuracy, 3.0)
        val (aLat, aLon, aTime) = from ?: return restart(newLat, newLon, error, now)
        val gap = now - time
        if (gap <= 0) return null
        // Nobody runs 12 metres a second. If it keeps saying so, that's where you really are.
        if (Runs.apart(aLat, aLon, newLat, newLon) > 12 * max(1.0, now - aTime) + error) {
            odd++
            return if (odd < 5) null else restart(newLat, newLon, error, now)
        }
        odd = 0
        variance += gap * 9
        val trust = variance / (variance + error * error)
        lat += trust * (newLat - lat); lon += trust * (newLon - lon)
        variance *= 1 - trust
        time = now
        val moved = Runs.apart(aLat, aLon, lat, lon)
        if (moved < max(4.0, error * 0.4)) return null
        from = Triple(lat, lon, now)
        return Next(lat, lon, moved)
    }

    private fun restart(newLat: Double, newLon: Double, error: Double, now: Double): Next {
        lat = newLat; lon = newLon; variance = error * error; time = now; odd = 0
        from = Triple(lat, lon, now)
        return Next(lat, lon, 0.0)
    }
}

/**
 * Metres from steps alone. Steps get longer the taller you are and the quicker they come, so a jog and a sprint count differently.
 * What's left over is what [Strides] learns.
 */
class StepDistance(private val cm: Double, private val kind: RunKind) {
    var meters = 0.0; private set
    private var steps = 0; private var time = 0.0
    private var rate = if (kind == RunKind.Run) 2.6 else 1.8

    /** Takes the steps so far and the moment, in seconds. */
    fun add(total: Int, now: Double) {
        val new = total - steps; val gap = now - time
        if (new <= 0) return
        // Counters often report in bunches, so a rate only means something over a few seconds.
        if (time > 0 && gap >= 2) { val fresh = new / gap; if (fresh in 1.0..4.0) rate = rate * 0.4 + fresh * 0.6 }
        meters += new * length(rate)
        steps = total; time = now
    }
    private fun length(rate: Double) = cm / 100 * (if (kind == RunKind.Run) 0.36 else 0.31) * sqrt(rate)
}

/** A run that's still going. It's written to a file as it goes, so it survives the app being closed. Moments are in seconds. */
@Serializable
data class LiveRun(
    val id: String = newId(),
    val kind: RunKind,
    val treadmill: Boolean,
    val parts: List<Part>,
    val meters: Double = 0.0,
    val steps: Int = 0,
    /** Metres from the step counter alone, before learning your stride. */
    val counted: Double = 0.0,
    val points: List<RoutePoint> = emptyList(),
    val hundreds: List<Double> = emptyList(),
    val lastTime: Double = 0.0,
) {
    @Serializable data class Part(val from: Double, val to: Double? = null)

    val isPaused: Boolean get() = parts.last().to != null
    fun seconds(now: Double): Double = parts.sumOf { max(0.0, (it.to ?: now) - it.from) }

    /** Moves on to a new total distance, noting when each 100 metres went by. */
    fun advance(new: Double, time: Double): LiveRun {
        if (new <= meters) return this
        val marks = hundreds.toMutableList()
        while ((marks.size + 1) * 100.0 <= new) {
            val t = lastTime + (time - lastTime) * ((marks.size + 1) * 100.0 - meters) / (new - meters)
            marks += (max(t, marks.lastOrNull() ?: 0.0) * 10).roundToInt() / 10.0
        }
        return copy(meters = new, hundreds = marks, lastTime = time)
    }

    fun log(kg: Double, now: Double): RunLog {
        val seconds = seconds(now)
        return RunLog(id, kind, parts.first().from, parts.last().to ?: now, Math.round(seconds).toDouble(), meters, steps, Runs.calories(meters, seconds, kg), treadmill, hundreds, if (treadmill) counted else null)
    }
}

/** How well the step distance fits you, learned from GPS runs and from what a treadmill says. */
@Serializable
data class Strides(val run: Double? = null, val walk: Double? = null) {
    fun factor(kind: RunKind) = (if (kind == RunKind.Run) run else walk) ?: 1.0
    /** [weight] is how much to believe the new measurement over the old ones. */
    fun learn(kind: RunKind, counted: Double, real: Double, weight: Double): Strides {
        if (counted <= 200 || real <= 0 || real / counted !in 0.5..2.0) return this
        val old = if (kind == RunKind.Run) run else walk
        val value = if (old == null) real / counted else old * (1 - weight) + real / counted * weight
        return if (kind == RunKind.Run) copy(run = value) else copy(walk = value)
    }
}
