package com.hanson.trackr

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.UUID

// Everything the app stores, in the same format as the iPhone app. It all lives in one file on the phone.

fun newId(): String = UUID.randomUUID().toString().uppercase()

/** The iPhone app saves moments as seconds since 2001, so this one does too. */
object Moment {
    private const val START = 978_307_200.0
    fun now(): Double = System.currentTimeMillis() / 1000.0 - START
    fun of(time: LocalDateTime): Double = time.atZone(ZoneId.systemDefault()).toEpochSecond() - START
    fun minutes(moment: Double): Int {
        val time = java.time.Instant.ofEpochMilli(((moment + START) * 1000).toLong()).atZone(ZoneId.systemDefault())
        return time.hour * 60 + time.minute
    }
}

@Serializable
data class PlanItem(
    val id: String = newId(),
    val title: String = "",
    val note: String = "",
    /** The day a one-off task belongs to, as yyyy-MM-dd. */
    val day: String = Day.key(LocalDate.now()),
    /** Minutes after midnight, or null for any time. */
    val minutes: Int? = null,
    val remind: Boolean = false,
    /** 3 high, 2 medium, 1 low */
    val priority: Int? = null,
    /** The routine that repeats it. Null means it's just for its day. */
    val routine: String? = null,
    val nudge: Nudge? = null,
)

/** How a reminder comes: how early, and whether it rings like an alarm. None means a notification at the time. */
@Serializable
data class Nudge(val before: Int = 0, val alarm: Boolean = false) {
    companion object {
        val choices = listOf(0, 5, 10)
        fun label(before: Int) = if (before == 0) "At the time" else "$before min before"
    }
}

/** A task added before, so it can go on another day without typing it again. */
@Serializable
data class KnownTask(
    val title: String,
    val note: String = "",
    val minutes: Int? = null,
    val priority: Int? = null,
    val uses: Int = 1,
    val last: String,
) {
    val key: String get() = key(title)
    companion object { fun key(title: String) = title.trim().lowercase() }
}

/** A set of tasks that comes back on the days you pick. 1 = Sunday ... 7 = Saturday */
@Serializable
data class DayRoutine(val id: String = newId(), val name: String = "", val weekdays: Set<Int> = (1..7).toSet())

@Serializable
data class Medicine(
    val id: String = newId(),
    val name: String = "",
    val dose: String = "",
    val times: List<Int> = listOf(8 * 60),
    val remind: Boolean = true,
    val nudge: Nudge? = null,
)

@Serializable
enum class ThemeID {
    @SerialName("lemon") Lemon, @SerialName("ember") Ember, @SerialName("cobalt") Cobalt,
    @SerialName("sunset") Sunset, @SerialName("mint") Mint, @SerialName("signal") Signal,
    @SerialName("mono") Mono, @SerialName("plain") Plain, @SerialName("gray") Gray,
}

enum class Shade { Phone, Light, Dark }

@Serializable
data class AppSettings(
    val name: String = "",
    val theme: ThemeID = ThemeID.Lemon,
    val dark: Boolean = false,
    val matchPhone: Boolean = true,
    val showNutrition: Boolean = true,
    val showMedicine: Boolean = true,
    val showWater: Boolean = true,
    val showWorkouts: Boolean = true,
    val restSeconds: Int = 90,
    /** Runs and walks in miles instead of kilometres. */
    val miles: Boolean = false,
    /** Learned for this phone's step counter. The iPhone app counts differently, so it keeps its own. */
    val androidStrides: Strides = Strides(),
    /** Millilitres a day, shared out over eight drops. */
    val waterMl: Int = 2000,
    val calorieGoal: Int = 2200,
    val proteinGoal: Int = 140,
    val carbsGoal: Int = 240,
    val fatGoal: Int = 75,
    val weightInKg: Boolean = false,
    val body: BodyInfo = BodyInfo(),
    /** A nudge every morning to add anything extra for the day. */
    val planReminder: Boolean = true,
    val planAt: Int = 5 * 60,
    /** Whether the welcome screen has been filled in. */
    val welcomed: Boolean = false,
    /** Tasks with a time remind you by themselves. Missing in files from before 0.5. */
    val timedRemind: Boolean = true,
) {
    val shade: Shade get() = if (matchPhone) Shade.Phone else if (dark) Shade.Dark else Shade.Light
    fun with(shade: Shade) =
        copy(matchPhone = shade == Shade.Phone, dark = if (shade == Shade.Phone) dark else shade == Shade.Dark)
}

@Serializable
data class AppData(
    val items: List<PlanItem> = emptyList(),
    val dayRoutines: List<DayRoutine> = emptyList(),
    val knownTasks: List<KnownTask> = emptyList(),
    val medicines: List<Medicine> = emptyList(),
    val foods: List<FoodEntry> = emptyList(),
    /** Food planned for a day but not eaten yet. Kept apart, so nothing counts it. */
    val plannedFoods: List<FoodEntry> = emptyList(),
    val savedFoods: List<FoodItem> = emptyList(),
    val savedMeals: List<SavedMeal> = emptyList(),
    val weights: List<WeightEntry> = emptyList(),
    /** day -> row -> when it was ticked */
    val done: Map<String, Map<String, Double>> = emptyMap(),
    /** day -> row -> new time after tapping Later */
    val moved: Map<String, Map<String, Int>> = emptyMap(),
    /** day -> each amount of water */
    val waterLog: Map<String, List<Sip>> = emptyMap(),
    val foodPlans: List<FoodPlan> = emptyList(),
    val routines: List<WorkoutRoutine> = emptyList(),
    val folders: List<String> = emptyList(),
    val workouts: List<WorkoutLog> = emptyList(),
    val activeWorkout: WorkoutLog? = null,
    val runs: List<RunLog> = emptyList(),
    /** food -> the icon you chose for it */
    val foodIcons: Map<String, String> = emptyMap(),
    /** day -> full drops, out of eight. From before 0.4, and empty once moved over. */
    val water: Map<String, Int> = emptyMap(),
    /** day -> millilitres in one drop, so changing the goal doesn't rewrite older days */
    val waterDrop: Map<String, Double> = emptyMap(),
    val settings: AppSettings = AppSettings(),
)

/** Water you drank. Amounts from before 0.4 have no time. */
@Serializable
data class Sip(val id: String = newId(), val ml: Double, val at: Double? = null)

object Water {
    /** Water used to be logged in eight drops. Only read to move old files over. */
    const val DROPS = 8

    /** "1.25 / 2 L", and it keeps counting past the goal. */
    fun progress(ml: Double, goal: Double): String = "${num(ml / 1000)} / ${num(goal / 1000)} L"

    /** "750 ml", "1.25 L" */
    fun text(ml: Double): String {
        if (ml < 999.5) return "${Math.round(ml)} ml"
        val litres = Math.round(ml / 10) / 100.0
        return (if (litres % 1.0 == 0.0) litres.toInt().toString() else litres.toString()) + " L"
    }
}

/** One line on the Today screen, whatever it came from. */
data class DayRow(
    val id: String,
    val source: Source,
    val title: String,
    val note: String,
    val icon: String,
    val minutes: Int?,
    val doneAt: Double?,
    val priority: Int = 0,
    /** The name of the routine it came from. */
    val routine: String? = null,
) {
    sealed interface Source {
        data class Item(val id: String) : Source
        data class Dose(val id: String) : Source
        data class Workout(val id: String) : Source
    }
    val isDone: Boolean get() = doneAt != null
}

object Day {
    fun key(date: LocalDate): String = date.toString()
    /** 1 = Sunday ... 7 = Saturday, like the iPhone. */
    fun weekday(date: LocalDate): Int = date.dayOfWeek.value % 7 + 1
    fun date(key: String): LocalDate? = runCatching { LocalDate.parse(key) }.getOrNull()
    fun add(days: Long, key: String): String = date(key)?.plusDays(days)?.let(::key) ?: key
    /** "Today", "Tomorrow", "Yesterday" or "Thursday, Dec 31". */
    fun name(key: String, today: String): String = when (key) {
        today -> "Today"
        add(1, today) -> "Tomorrow"
        add(-1, today) -> "Yesterday"
        else -> date(key)?.format(java.time.format.DateTimeFormatter.ofPattern("EEEE, MMM d", java.util.Locale.US)) ?: key
    }

    val letters = listOf("S", "M", "T", "W", "T", "F", "S")
    val names = listOf("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")
    fun list(days: Set<Int>): String = when {
        days.size == 7 -> "Every day"
        days == setOf(2, 3, 4, 5, 6) -> "Weekdays"
        days == setOf(1, 7) -> "Weekends"
        else -> days.sorted().joinToString(", ") { names[it - 1] }
    }
}

private fun text(count: Int, one: String, many: String) = if (count == 1) "1 $one" else "$count $many"
fun tasks(count: Int) = text(count, "task", "tasks")

// What belongs on a day

private val byTime = compareBy<DayRow>({ it.minutes ?: 9999 }, { -it.priority }, { it.title })

fun AppData.routineOf(item: PlanItem): DayRoutine? = item.routine?.let { id -> dayRoutines.firstOrNull { it.id == id } }

fun AppData.tasksIn(routine: String): List<PlanItem> =
    items.filter { it.routine == routine }.sortedWith(compareBy({ it.minutes ?: 9999 }, { it.title }))

fun AppData.doses(date: LocalDate): List<DayRow> {
    val ticks = done[Day.key(date)].orEmpty()
    return medicines.flatMap { med ->
        med.times.map { time ->
            val key = "${med.id}-$time"
            DayRow(key, DayRow.Source.Dose(med.id), med.name, med.dose, "pill", time, ticks[key])
        }
    }.sortedBy { it.minutes }
}

/** Everything that belongs on a day, in order. */
fun AppData.rows(date: LocalDate): List<DayRow> {
    val today = Day.key(date)
    val ticks = done[today].orEmpty()
    val later = moved[today].orEmpty()
    val out = mutableListOf<DayRow>()
    for (item in items) {
        val routine = routineOf(item)
        // One-off tasks stay on their own day. Only routines bring tasks back.
        val fits = if (item.routine == null) item.day == today else routine != null && Day.weekday(date) in routine.weekdays
        if (!fits) continue
        out += DayRow(
            item.id, DayRow.Source.Item(item.id), item.title, item.note, if (routine == null) "list" else "repeat",
            later[item.id] ?: item.minutes, ticks[item.id], item.priority ?: 0, routine?.name,
        )
    }
    if (settings.showWorkouts) for (routine in routines) if (Day.weekday(date) in routine.weekdays) {
        val count = routine.exercises.size
        out += DayRow(routine.id, DayRow.Source.Workout(routine.id), routine.name, if (count == 1) "1 exercise" else "$count exercises", "dumbbell",
            later[routine.id] ?: routine.minutes, ticks[routine.id])
    }
    if (settings.showMedicine) out += doses(date).map { it.copy(minutes = later[it.id] ?: it.minutes) }
    return out.sortedWith(byTime)
}

/** One-off tasks from the last two weeks that never got done. They don't move to today by themselves. */
fun AppData.unfinished(before: String): List<PlanItem> {
    val oldest = Day.add(-14, before)
    return items.filter { item ->
        item.routine == null && item.day < before && item.day >= oldest && done.values.none { item.id in it }
    }.sortedByDescending { it.day }
}

// Changes. Each one gives back a new copy.

fun AppData.remember(item: PlanItem): AppData {
    val key = KnownTask.key(item.title)
    if (key.isEmpty()) return this
    val old = knownTasks.firstOrNull { it.key == key }
    val new = KnownTask(item.title, item.note, item.minutes, item.priority, (old?.uses ?: 0) + 1, item.day)
    // Newest at the end, so the oldest go first when it's full.
    return copy(knownTasks = (knownTasks.filter { it.key != key } + new).takeLast(300))
}

fun AppData.forget(task: KnownTask) = copy(knownTasks = knownTasks.filter { it.key != task.key })

/** Tasks from before that fit what's typed, the ones used most first. Leaves out [without]. */
fun AppData.suggestions(typed: String, without: List<String> = emptyList(), limit: Int = 12): List<KnownTask> {
    val text = KnownTask.key(typed)
    val skip = without.map(KnownTask::key).toSet()
    return knownTasks.withIndex()
        .filter { (_, task) -> task.key !in skip && task.key != text && text in task.key }
        .sortedWith(compareBy({ !it.value.key.startsWith(text) }, { -it.value.uses }, { -it.index }))
        .take(limit).map { it.value }
}

fun AppData.toggle(row: DayRow, today: String): AppData {
    val ticks = done[today].orEmpty()
    return copy(done = done + (today to if (row.isDone) ticks - row.id else ticks + (row.id to Moment.now())))
}

fun AppData.later(row: DayRow, today: String, now: Int): AppData {
    val next = minOf(23 * 60 + 55, (maxOf(now, row.minutes ?: 0) + 60) / 5 * 5)
    return copy(moved = moved + (today to moved[today].orEmpty() + (row.id to next)))
}

/** A one-off task for today, typed on the planning screen. */
fun AppData.plan(title: String, today: String): AppData {
    val name = title.trim()
    if (name.isEmpty()) return this
    // Typed the same as before: it keeps the time, note and priority it had.
    val old = knownTasks.firstOrNull { it.key == KnownTask.key(name) }
    val item = PlanItem(title = name, note = old?.note ?: "", day = today, minutes = old?.minutes, remind = old?.minutes != null, priority = old?.priority)
    return copy(items = items + item).remember(item)
}

fun AppData.save(item: PlanItem): AppData =
    if (items.any { it.id == item.id }) copy(items = items.map { if (it.id == item.id) item else it })
    else copy(items = items + item).remember(item)

/** Adds a medicine or changes one. A dose already taken today stays taken when its time moves. */
fun AppData.save(medicine: Medicine, today: String): AppData {
    val before = medicines.firstOrNull { it.id == medicine.id } ?: return copy(medicines = medicines + medicine)
    val new = copy(medicines = medicines.map { if (it.id == medicine.id) medicine else it })
    val pairs = before.times.sorted().zip(medicine.times.sorted())
    if (before.times.size != medicine.times.size || pairs.all { it.first == it.second }) return new
    val ticks = done[today].orEmpty(); val later = moved[today].orEmpty()
    fun key(time: Int) = "${medicine.id}-$time"
    val old = before.times.map(::key).toSet()
    val ticked = pairs.mapNotNull { (from, to) -> ticks[key(from)]?.let { key(to) to it } }
    // A time put off with Later only makes sense for the time it had.
    val put = pairs.filter { it.first == it.second }.mapNotNull { (time, _) -> later[key(time)]?.let { key(time) to it } }
    return new.copy(done = done + (today to ticks - old + ticked), moved = moved + (today to later - old + put))
}

fun AppData.deleteMedicine(id: String) = copy(medicines = medicines.filter { it.id != id })

/** Saves a routine and its tasks in one go. */
fun AppData.save(routine: DayRoutine, tasks: List<PlanItem>): AppData {
    val kept = tasks.map { it.id }.toSet()
    var new = copy(
        dayRoutines = if (dayRoutines.any { it.id == routine.id }) dayRoutines.map { if (it.id == routine.id) routine else it } else dayRoutines + routine,
        items = items.filter { it.routine != routine.id || it.id in kept },
    )
    for (task in tasks) new = new.save(task.copy(routine = routine.id))
    return new
}

fun AppData.deleteRoutine(id: String) =
    copy(dayRoutines = dayRoutines.filter { it.id != id }, items = items.filter { it.routine != id })

/** Millilitres so far. */
fun AppData.water(day: String): Double = waterLog[day].orEmpty().sumOf { it.ml }
fun AppData.drink(ml: Double, day: String, at: Double?) = copy(waterLog = waterLog + (day to waterLog[day].orEmpty() + Sip(ml = ml, at = at)))
fun AppData.unDrink(id: String, day: String) = copy(waterLog = waterLog + (day to waterLog[day].orEmpty().filter { it.id != id }))

/** Before 0.5 a time alone didn't remind you, which nobody expected. This turns it on once, for what's still to come. */
fun AppData.remindTimed(today: String) = copy(
    items = items.map { if (it.minutes != null && (it.routine != null || it.day >= today)) it.copy(remind = true) else it },
    settings = settings.copy(timedRemind = true),
)

/** Brings files from older versions up to date. */
fun AppData.upToDate(today: String): AppData {
    if (water.isEmpty()) return this
    val now = settings.waterMl.toDouble() / Water.DROPS
    val moved = water.filter { it.value > 0 && it.key !in waterLog }
        .mapValues { (day, drops) -> listOf(Sip(ml = Math.round(drops * (if (day == today) now else waterDrop[day] ?: now)).toDouble())) }
    return copy(waterLog = waterLog + moved, water = emptyMap(), waterDrop = emptyMap())
}

// Reminders

data class Reminder(val at: LocalDateTime, val id: String, val title: String, val text: String, val alarm: Boolean = false)

fun AppData.planText(date: LocalDate): String {
    val count = items.count { item -> routineOf(item)?.weekdays?.contains(Day.weekday(date)) == true }
    return if (count == 0) "What do you want to get done today?" else "${tasks(count)} from your routines today. Anything to add?"
}

/** Every reminder on one day that isn't about something already done. One that comes early can fall on the day before. */
fun AppData.reminders(date: LocalDate): List<Reminder> {
    val key = Day.key(date)
    fun make(minutes: Int, id: String, title: String, text: String, nudge: Nudge?): Reminder {
        val before = nudge?.before ?: 0
        return Reminder(date.atTime(minutes / 60, minutes % 60).minusMinutes(before.toLong()), id, title,
            if (before == 0) text else "In $before minutes. $text".trim(), nudge?.alarm == true)
    }
    val out = mutableListOf<Reminder>()
    if (settings.planReminder) out += make(settings.planAt, "plan-$key", "Plan your day", planText(date), null)
    for (row in rows(date)) {
        val minutes = row.minutes ?: continue
        if (row.isDone) continue
        when (val from = row.source) {
            // The medicine's name stays off the lock screen on purpose.
            is DayRow.Source.Dose -> medicines.firstOrNull { it.id == from.id && it.remind }?.let {
                out += make(minutes, "med-$key-${row.id}", "Time for your medicine", "Open Trackr to tick it off.", it.nudge)
            }
            is DayRow.Source.Item -> items.firstOrNull { it.id == from.id && it.remind }?.let { out += make(minutes, "item-$key-${row.id}", row.title, row.note, it.nudge) }
            is DayRow.Source.Workout -> {}
        }
    }
    return out.sortedBy { it.at }
}

fun AppData.reminders(from: LocalDate, to: LocalDate): List<Reminder> =
    generateSequence(from) { it.plusDays(1) }.takeWhile { it <= to }.flatMap { reminders(it) }.toList()

/** The next ones after a moment, over the coming week. */
fun AppData.upcoming(after: LocalDateTime, limit: Int): List<Reminder> =
    reminders(after.toLocalDate(), after.toLocalDate().plusDays(8)).filter { it.at > after }.sortedBy { it.at }.take(limit)
