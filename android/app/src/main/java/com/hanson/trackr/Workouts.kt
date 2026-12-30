package com.hanson.trackr

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import kotlinx.serialization.Serializable
import java.io.File
import java.time.LocalDate
import kotlin.math.max

// Workouts, in the same format as the iPhone app.

@Serializable data class Exercise(val id: String = newId(), val name: String = "", val sets: Int = 3, /** Seconds: null uses the usual one from settings, 0 is off. */ val rest: Int? = null)
@Serializable data class WorkoutRoutine(val id: String = newId(), val name: String = "", val exercises: List<Exercise> = emptyList(), val weekdays: Set<Int> = emptySet(), val folder: String? = null, val minutes: Int? = null)
@Serializable data class SetLog(val id: String = newId(), val weight: Double = 0.0, val reps: Int = 0, val done: Boolean = false)
@Serializable data class ExerciseLog(val id: String = newId(), val name: String = "", val sets: List<SetLog> = emptyList(), val rest: Int? = null, val note: String? = null)
@Serializable data class WorkoutLog(val id: String = newId(), val routineID: String? = null, val name: String = "", val start: Double = Moment.now(), val end: Double? = null, val exercises: List<ExerciseLog> = emptyList()) {
    val doneSets get() = exercises.sumOf { e -> e.sets.count { it.done } }
    val totalSets get() = exercises.sumOf { it.sets.size }
    val volume get() = exercises.flatMap { it.sets }.filter { it.done }.sumOf { it.weight * it.reps }
    val minutes get() = if (end == null) 0 else max(1, ((end - start) / 60).toInt())
    val date: LocalDate get() = java.time.Instant.ofEpochMilli(((start + 978_307_200.0) * 1000).toLong()).atZone(java.time.ZoneId.systemDefault()).toLocalDate()
}

data class Best(val name: String, val set: SetLog, val date: LocalDate)

fun AppData.lastSets(name: String): List<SetLog> =
    workouts.asReversed().firstNotNullOfOrNull { log -> log.exercises.firstOrNull { Library.key(it.name) == Library.key(name) } }?.sets.orEmpty()

fun AppData.startWorkout(routine: WorkoutRoutine?): AppData {
    val logs = routine?.exercises.orEmpty().map { exercise ->
        val last = lastSets(exercise.name)
        ExerciseLog(name = exercise.name, rest = exercise.rest, sets = List(max(1, exercise.sets)) { i -> (last.getOrNull(i) ?: last.lastOrNull()).let { SetLog(weight = it?.weight ?: 0.0, reps = it?.reps ?: 0) } })
    }
    return copy(activeWorkout = WorkoutLog(routineID = routine?.id, name = routine?.name ?: "Workout", exercises = logs))
}

/** Keeps the sets that were ticked. Nothing ticked means nothing to keep. */
fun AppData.finishWorkout(today: String): AppData {
    val log = activeWorkout ?: return this
    val kept = log.exercises.map { e -> e.copy(sets = e.sets.filter { it.done }) }.filter { it.sets.isNotEmpty() }
    if (kept.isEmpty()) return copy(activeWorkout = null)
    val ticks = done[today].orEmpty()
    return copy(activeWorkout = null, workouts = workouts + log.copy(exercises = kept, end = Moment.now()),
        done = if (log.routineID == null) done else done + (today to ticks + (log.routineID to Moment.now())))
}

/** Adds exercises to the workout in progress, filled in from last time. */
fun AppData.addExercises(names: List<String>) = changeWorkout { log ->
    log.copy(exercises = log.exercises + names.map { name -> ExerciseLog(name = name, sets = lastSets(name).map { SetLog(weight = it.weight, reps = it.reps) }.ifEmpty { listOf(SetLog()) }) })
}
fun AppData.changeWorkout(edit: (WorkoutLog) -> WorkoutLog) = if (activeWorkout == null) this else copy(activeWorkout = edit(activeWorkout))
fun AppData.changeExercise(id: String, edit: (ExerciseLog) -> ExerciseLog) = changeWorkout { log -> log.copy(exercises = log.exercises.map { if (it.id == id) edit(it) else it }) }
fun AppData.changeSet(exercise: String, id: String, edit: (SetLog) -> SetLog) = changeExercise(exercise) { e -> e.copy(sets = e.sets.map { if (it.id == id) edit(it) else it }) }

/** Changing the rest in a workout also changes it in the routine it came from. */
fun AppData.setRest(seconds: Int, exercise: ExerciseLog) = changeExercise(exercise.id) { it.copy(rest = seconds) }.copy(routines = routines.map { r ->
    if (r.id != activeWorkout?.routineID) r else r.copy(exercises = r.exercises.map { if (Library.key(it.name) == Library.key(exercise.name)) it.copy(rest = seconds) else it })
})

fun AppData.save(routine: WorkoutRoutine) = copy(routines = if (routines.any { it.id == routine.id }) routines.map { if (it.id == routine.id) routine else it } else routines + routine)
fun AppData.deleteWorkoutRoutine(id: String) = copy(routines = routines.filter { it.id != id })
fun AppData.deleteFolder(name: String) = copy(folders = folders - name, routines = routines.map { if (it.folder == name) it.copy(folder = null) else it })

/** The heaviest set of each exercise, newest first. */
val AppData.records: List<Best> get() {
    val best = linkedMapOf<String, Best>()
    for (log in workouts) for (e in log.exercises) for (set in e.sets) {
        if (set.weight <= 0 || (best[Library.key(e.name)]?.set?.weight ?: 0.0) >= set.weight) continue
        best[Library.key(e.name)] = Best(e.name, set, log.date)
    }
    return best.values.sortedByDescending { it.date }
}

val AppData.recentExercises: List<String> get() =
    (workouts.asReversed().flatMap { log -> log.exercises.map { it.name } } + routines.flatMap { r -> r.exercises.map { it.name } }).filter { it.isNotEmpty() }.distinctBy(Library::key).take(8)

fun <T> List<T>.moved(index: Int, by: Int): List<T> {
    if (index !in indices || index + by !in indices) return this
    return toMutableList().apply { add(index + by, removeAt(index)) }
}

fun restLabel(seconds: Int) = when {
    seconds == 0 -> "OFF"
    seconds < 60 -> "${seconds}s"
    seconds % 60 == 0 -> "${seconds / 60}min"
    else -> "${seconds / 60}min ${seconds % 60}s"
}

/** One exercise from the built-in library. */
@Serializable
data class LibraryExercise(val id: String, val name: String, val muscle: String, val also: List<String> = emptyList(), val gear: String, val kind: String = "", val pics: Int = 0,
                           val how: List<String> = emptyList(), val top: Boolean = false, val aka: String? = null, /** True when the pictures are drawings. */ val art: Boolean = false, val tags: String? = null) {
    val words: String by lazy { Library.plain(listOfNotNull(name, aka, tags, muscle, gear).joinToString(" ")) }
}

object Library {
    lateinit var context: Context
    /** Read from the app's own files the first time it's needed. */
    val all: List<LibraryExercise> by lazy {
        runCatching { json.decodeFromString<List<LibraryExercise>>(context.assets.open("library.json").use { it.readBytes().decodeToString() }) }.getOrDefault(emptyList()).sortedBy { it.name.lowercase() }
    }
    val muscles by lazy { all.map { it.muscle }.distinct().sorted() }
    val gear by lazy { all.map { it.gear }.distinct().sorted() }
    private val index by lazy { all.filter { it.aka != null }.associateBy { key(it.aka!!) } + all.associateBy { key(it.name) } }
    /** "Chest-Supported" and "chest supported" should find the same thing. */
    fun plain(text: String) = text.lowercase().replace("-", " ")
    fun key(name: String) = name.trim().lowercase()
    fun find(name: String) = index[key(name)]

    /** Ones with all the words in their name come first, then the common ones. */
    fun search(text: String, muscle: String?, gear: String?): List<LibraryExercise> {
        val words = plain(text.trim()).split(" ").filter { it.isNotEmpty() }
        return all.filter { e -> (muscle == null || e.muscle == muscle) && (gear == null || e.gear == gear) && words.all { it in e.words } }
            .sortedBy { e -> val name = plain(e.name); (if (words.all { it in name }) 0 else 2) + (if (e.top) 0 else 1) }
    }
}

/** Exercise pictures: yours if you picked one, or the built-in drawing. */
object Pictures {
    /** Goes up when one of yours changes, so what's on screen loads again. */
    var version by mutableIntStateOf(0)
    private val small = android.util.LruCache<String, Bitmap>(120)

    private fun file(context: Context, name: String) = File(File(context.filesDir, "pictures").apply { mkdirs() }, Library.key(name).map { if (it.isLetterOrDigit()) it else '-' }.joinToString("") + ".jpg")
    fun own(context: Context, name: String): Bitmap? = file(context, name).takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.path) }

    fun set(context: Context, name: String, uri: Uri?) {
        if (uri == null) file(context, name).delete()
        else decode(context, uri, 1000)?.let { picture -> file(context, name).outputStream().use { picture.compress(Bitmap.CompressFormat.JPEG, 88, it) } }
        small.remove(Library.key(name)); version++
    }

    /** Reads a picture you chose, no bigger than it needs to be. */
    fun decode(context: Context, uri: Uri, most: Int): Bitmap? = runCatching {
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri)) { decoder, info, _ ->
            val k = minOf(1f, most / maxOf(info.size.width, info.size.height).toFloat())
            decoder.setTargetSize(max(1, (info.size.width * k).toInt()), max(1, (info.size.height * k).toInt()))
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        }
    }.getOrNull()

    fun builtIn(exercise: LibraryExercise, index: Int): Bitmap? =
        if (index >= exercise.pics) null else runCatching { Library.context.assets.open("${exercise.id}-$index.jpg").use { BitmapFactory.decodeStream(it) } }.getOrNull()

    fun thumb(context: Context, name: String): Bitmap? {
        small.get(Library.key(name))?.let { return it }
        val exercise = Library.find(name)
        // The second drawing is the working position.
        val full = own(context, name) ?: exercise?.takeIf { it.art }?.let { builtIn(it, max(0, it.pics - 1)) } ?: return null
        val k = 170f / minOf(full.width, full.height).coerceAtLeast(1)
        return Bitmap.createScaledBitmap(full, (full.width * k).toInt().coerceAtLeast(1), (full.height * k).toInt().coerceAtLeast(1), true).also { small.put(Library.key(name), it) }
    }
}
