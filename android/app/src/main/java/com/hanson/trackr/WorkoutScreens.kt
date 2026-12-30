package com.hanson.trackr

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Slides over the whole app, bar included. */
@Composable
fun FullScreen(open: Boolean, close: () -> Unit, content: @Composable () -> Unit) {
    val theme = LocalTheme.current
    AnimatedVisibility(open, enter = slideInVertically(tween(280)) { it }, exit = slideOutVertically(tween(220)) { it }) {
        BackHandler(open, close)
        // Taps on empty places mustn't reach the page underneath.
        Box(Modifier.fillMaxSize().background(theme.background).clickable(remember { MutableInteractionSource() }, null) {}) { content() }
    }
}

@Composable
fun WorkoutsScreen() = Page {
    var running by remember { mutableStateOf(RunEngine.live != null) }
    LaunchedEffect(RunEngine.live != null) { if (RunEngine.live != null) running = true }
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(24.dp, Alignment.CenterHorizontally)) {
        Side("Workouts", !running) { running = false }
        Side("Runs", running) { running = true }
    }
    if (running) RunsTab() else WorkoutsTab()
}

@Composable
private fun Side(name: String, on: Boolean, pick: () -> Unit) {
    val theme = LocalTheme.current
    val line by animateFloatAsState(if (on) 1f else 0f, tween(200), label = "side")
    Box(Modifier.semantics { selected = on; heading() }.tap(action = pick).heightIn(min = 44.dp).drawWithContent {
        drawContent()
        val h = 3.dp.toPx()
        if (line > 0) drawRoundRect(theme.ink, Offset(size.width * (1 - line) / 2, size.height - h - 2.dp.toPx()), Size(size.width * line, h), CornerRadius(h))
    }, Alignment.Center) { T(name, Type.title, if (on) theme.ink else theme.secondary.copy(alpha = 0.7f), Modifier.padding(bottom = 6.dp)) }
}

@Composable
private fun WorkoutsTab() {
    val theme = LocalTheme.current
    val data = Store.data
    var editing by remember { mutableStateOf<WorkoutRoutine?>(null) }
    var deleting by remember { mutableStateOf<WorkoutRoutine?>(null) }
    var exploring by remember { mutableStateOf(false) }
    var naming by remember { mutableStateOf(false) }
    fun begin(routine: WorkoutRoutine?) { Store.change { if (activeWorkout == null) startWorkout(routine) else this }; Store.training = true }

    val active = data.activeWorkout
    if (active != null) Card {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { T("In progress", Type.subMedium); T(active.name, Type.big); T("${active.doneSets} of ${active.totalSets} sets done") }
        FlatButton("Resume workout", Modifier.fillMaxWidth(), "play") { Store.training = true }
    } else Tile("plus", "Start empty workout", Modifier.fillMaxWidth()) { begin(null) }

    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { SectionTitle("Routines") }
            IconButton("folder-add", "New folder") { naming = true }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Tile("clipboard", "New routine", Modifier.weight(1f)) { editing = WorkoutRoutine() }
            Tile("search", "Explore", Modifier.weight(1f)) { exploring = true }
        }
        for (folder in data.folders) Group(folder, data.routines.filter { it.folder == folder }, true, { begin(it) }, { editing = it }) { deleting = it }
        Group("My routines", data.routines.filter { it.folder !in data.folders }, false, { begin(it) }, { editing = it }) { deleting = it }
    }

    val days = (6L downTo 0L).map { Store.date.minusDays(it) }
    WeekBars(days.map { day -> day to data.workouts.filter { it.date == day }.sumOf { it.minutes }.toDouble() }, 60.0, { "${it.toInt()}" },
        { trained -> if (trained == 0) null else "$trained ${if (trained == 1) "day" else "days"} trained" }) { "${it.toInt()} minutes" }

    val best = data.records.take(5)
    if (best.isNotEmpty()) Column {
        SectionTitle("Records")
        for (one in best) {
            Row(Modifier.heightIn(min = 54.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
                Icon("trend", color = theme.listIcon)
                Column(Modifier.weight(1f)) { T(one.name, Type.headline); T(one.date.format(DateTimeFormatter.ofPattern("MMM d, yyyy", Locale.US)), Type.foot, theme.secondary) }
                T("${num(one.set.weight)} lb x ${one.set.reps}", Type.headline)
            }
            if (one != best.last()) Line()
        }
    }

    editing?.let { one -> Sheet({ editing = null }) { WorkoutForm(one) } }
    if (exploring) Sheet({ exploring = false }) { LibrarySheet() }
    if (naming) NameDialog("New folder", { naming = false }) { name -> Store.change { if (name in folders) this else copy(folders = folders + name) } }
    deleting?.let { one -> Ask("Delete ${one.name}?", "Workouts you've already logged stay.", "Delete", { deleting = null }) { Store.change { deleteWorkoutRoutine(one.id) } } }
}

/** A week of columns, for minutes trained or distance covered. */
@Composable
fun WeekBars(days: List<Pair<java.time.LocalDate, Double>>, least: Double, label: (Double) -> String, detail: (Int) -> String?, spoken: (Double) -> String) {
    val theme = LocalTheme.current
    val top = maxOf(least, days.maxOf { it.second })
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionTitle("Last 7 days", detail(days.count { it.second > 0 }))
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.Bottom) {
            for ((day, value) in days) Column(Modifier.weight(1f).semantics(true) { contentDescription = "${Day.names[Day.weekday(day) - 1]}, ${spoken(value)}" }, Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
                T(if (value > 0) label(value) else "", Type.tiny, theme.secondary, lines = 1)
                if (value > 0) Box(Modifier.fillMaxWidth().height(maxOf(20.0, 76 * value / top).dp).box(theme.highlight, if (theme.isDark) theme.highlight else theme.outline, RoundedCornerShape(10.dp)))
                else Box(Modifier.fillMaxWidth().height(6.dp).background(theme.divider, CircleShape))
                T(Day.letters[Day.weekday(day) - 1], Type.foot, theme.secondary)
            }
        }
    }
}

@Composable
private fun NameDialog(title: String, close: () -> Unit, save: (String) -> Unit) {
    val theme = LocalTheme.current
    var name by remember { mutableStateOf("") }
    AlertDialog(close, { TextButton({ if (name.isNotBlank()) save(name.trim()); close() }) { T("Add", Type.headline, theme.ink) } },
        dismissButton = { TextButton(close) { T("Cancel", Type.headline, theme.ink) } }, title = { T(title, Type.section) }, text = { Field("Name", "Gym", name) { name = it } })
}

/** A wide flat button with its icon and title on the left. */
@Composable
private fun Tile(icon: String, title: String, modifier: Modifier, action: () -> Unit) {
    val theme = LocalTheme.current
    Row(modifier.tap(scale = 0.97f, action = action).box(if (theme.isDark) theme.card else theme.surface, if (theme.isDark) theme.card else theme.outline, RoundedCornerShape(20.dp)).height(46.dp).padding(horizontal = 16.dp),
        Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Icon(icon, 24.dp, theme.ink); T(title, Type.headline, lines = 1) }
}

@Composable
private fun Group(title: String, list: List<WorkoutRoutine>, isFolder: Boolean, begin: (WorkoutRoutine) -> Unit, edit: (WorkoutRoutine) -> Unit, delete: (WorkoutRoutine) -> Unit) {
    val theme = LocalTheme.current
    var open by remember(title) { mutableStateOf(true) }
    val turn by animateFloatAsState(if (open) 0f else -90f, label = "turn")
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).tap(scale = 0.99f) { open = !open }.heightIn(min = 44.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Icon("down", 16.dp, theme.secondary, Modifier.graphicsLayer { rotationZ = turn })
                T("$title (${list.size})", Type.subMedium, theme.secondary)
            }
            if (isFolder) Options("Options for the folder $title", "more") { item -> item("Delete folder") { Store.change { deleteFolder(title) } } }
        }
        if (!open) return@Column
        for (routine in list) key(routine.id) { RoutineCard(routine, { begin(routine) }, { edit(routine) }) { delete(routine) } }
        if (list.isEmpty()) T(if (isFolder) "Move a routine here from its menu." else "Tap New routine to make one, like Push or Legs.", color = theme.secondary)
    }
}

@Composable
private fun RoutineCard(routine: WorkoutRoutine, begin: () -> Unit, edit: () -> Unit, delete: () -> Unit) {
    val theme = LocalTheme.current
    val folders = Store.data.folders
    Column(Modifier.fillMaxWidth().box(theme.card, theme.outline, RoundedCornerShape(28.dp)).padding(18.dp), Arrangement.spacedBy(16.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f).tap(scale = 0.99f, action = edit).heightIn(min = 36.dp), Alignment.CenterStart) { T(routine.name, Type.section) }
                Options("Options for ${routine.name}", "more") { item ->
                    item("Edit", edit)
                    item("Duplicate") { Store.change { copy(routines = routines + routine.copy(id = newId(), name = "${routine.name} copy", weekdays = emptySet())) } }
                    for (folder in folders) if (folder != routine.folder) item("Move to $folder") { Store.change { save(routine.copy(folder = folder)) } }
                    if (routine.folder in folders) item("Move to My routines") { Store.change { save(routine.copy(folder = null)) } }
                    item("Delete", delete)
                }
            }
            T(if (routine.exercises.isEmpty()) "No exercises yet" else routine.exercises.joinToString { it.name }, color = if (theme.isDark) theme.secondary else theme.ink.copy(alpha = 0.75f), lines = 2)
            if (routine.weekdays.isNotEmpty()) {
                val today = Day.weekday(Store.date) in routine.weekdays
                T(if (today && routine.id in Store.data.done[Store.today].orEmpty()) "Done today" else if (today) routine.minutes?.let { "Today at ${timeText(it)}" } ?: "Planned today" else Day.list(routine.weekdays),
                    Type.foot.copy(fontWeight = Type.subMedium.fontWeight), modifier = Modifier.padding(top = 4.dp))
            }
        }
        FlatButton("Start routine", Modifier.fillMaxWidth(), height = 42.dp, action = begin)
    }
}

// Making a routine

@Composable
fun WorkoutForm(start: WorkoutRoutine) {
    val theme = LocalTheme.current
    var routine by remember { mutableStateOf(start) }
    var choosing by remember { mutableStateOf(false) }
    val exists = remember { Store.data.routines.any { it.id == start.id } }
    fun change(id: String, edit: (Exercise) -> Exercise) { routine = routine.copy(exercises = routine.exercises.map { if (it.id == id) edit(it) else it }) }
    SheetFrame(if (exists) "Edit routine" else "New routine", if (exists) "Save" else "Add routine", routine.name.isNotBlank(),
        save = { Store.change { save(routine.copy(name = routine.name.trim())) } }, delete = if (exists) ({ Store.change { deleteWorkoutRoutine(routine.id) } }) else null) {
        Field("Name", "Push day", routine.name) { routine = routine.copy(name = it) }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            T("Exercises", Type.headline)
            routine.exercises.forEachIndexed { i, item -> key(item.id) {
                Column(Modifier.padding(vertical = 6.dp), Arrangement.spacedBy(6.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        ExerciseThumb(item.name)
                        T(item.name, Type.headline, modifier = Modifier.weight(1f))
                        Options("Options for ${item.name}", "dots") { menu ->
                            if (i > 0) menu("Move up") { routine = routine.copy(exercises = routine.exercises.moved(i, -1)) }
                            if (i < routine.exercises.lastIndex) menu("Move down") { routine = routine.copy(exercises = routine.exercises.moved(i, 1)) }
                            menu("Remove") { routine = routine.copy(exercises = routine.exercises.filter { it.id != item.id }) }
                        }
                    }
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        RestMenu(item.rest ?: Store.data.settings.restSeconds) { rest -> change(item.id) { it.copy(rest = rest) } }
                        Spacer(Modifier.width(12.dp))
                        Stepper("", if (item.sets == 1) "1 set" else "${item.sets} sets", { change(item.id) { it.copy(sets = maxOf(1, it.sets - 1)) } }) { change(item.id) { it.copy(sets = minOf(12, it.sets + 1)) } }
                    }
                }
                Line()
            } }
            FlatButton("Add exercise", Modifier.fillMaxWidth().padding(top = 4.dp), "plus", quiet = true, height = 44.dp) { choosing = true }
        }
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            T("Show on Today (optional)", Type.headline)
            WeekdayPicker(routine.weekdays) { routine = routine.copy(weekdays = it) }
            if (routine.weekdays.isNotEmpty()) Column {
                Toggle("Set a time", routine.minutes != null) { routine = routine.copy(minutes = if (it) 9 * 60 else null) }
                routine.minutes?.let { time -> TimeRow("Time", time) { routine = routine.copy(minutes = it) } }
            }
        }
    }
    if (choosing) Sheet({ choosing = false }) { LibrarySheet { names -> routine = routine.copy(exercises = routine.exercises + names.map { Exercise(name = it) }) } }
}

@Composable
private fun RestMenu(rest: Int, change: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        SmallChip("timer", "Rest: ${restLabel(rest)}") { open = true }
        DropdownMenu(open, { open = false }) {
            for (n in (listOf(0, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300) + rest).distinct().sorted()) DropdownMenuItem({ T(restLabel(n)) }, { open = false; change(n) })
        }
    }
}

@Composable
private fun SmallChip(icon: String, title: String, action: () -> Unit) {
    val theme = LocalTheme.current
    Row(Modifier.tap(action = action).box(theme.quietButton, theme.quietOutline, RoundedCornerShape(14.dp)).height(40.dp).padding(horizontal = 14.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Icon(icon, 18.dp, theme.ink); T(title, Type.subMedium, lines = 1)
    }
}

// A workout in progress

@Composable
fun ActiveWorkoutScreen() {
    val theme = LocalTheme.current
    val context = LocalContext.current
    val haptics = LocalHapticFeedback.current
    val ask = rememberNotificationAsk()
    // The last one stays on screen while the page slides away.
    var log by remember { mutableStateOf(WorkoutLog()) }
    Store.data.activeWorkout?.let { log = it }
    var restEnds by remember { mutableStateOf<Double?>(null) }
    var choosing by remember { mutableStateOf(false) }
    var discarding by remember { mutableStateOf(false) }
    var detail by remember { mutableStateOf<String?>(null) }
    var now by remember { mutableDoubleStateOf(Moment.now()) }
    LaunchedEffect(Unit) { while (true) { now = Moment.now(); delay(500) } }
    fun rest(end: Double) { restEnds = end; Reminders.rest(context, maxOf(1, Math.ceil(end - Moment.now()).toInt())) }
    fun leave() { Reminders.cancelRest(context); Store.training = false }

    Box(Modifier.fillMaxSize().systemBarsPadding().imePadding()) {
        Column {
            Row(Modifier.padding(14.dp, 8.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                IconButton("down", "Close, keeps the workout going") { Store.training = false }
                T(log.name, Type.headline, modifier = Modifier.weight(1f), lines = 1)
                FlatButton("Finish", Modifier.width(92.dp), height = 40.dp) { Store.change { finishWorkout(Store.today) }; leave() }
            }
            Stats(log, now)
            Line()
            Column(Modifier.weight(1f).scrolls().padding(20.dp).padding(bottom = if (restEnds == null) 0.dp else 90.dp), Arrangement.spacedBy(36.dp)) {
                if (log.exercises.isEmpty()) T("Add an exercise to get going.", color = theme.secondary, modifier = Modifier.fillMaxWidth(), align = TextAlign.Center)
                log.exercises.forEachIndexed { i, exercise -> key(exercise.id) {
                    Section(exercise, i, log.exercises.lastIndex, { detail = exercise.name }) { set ->
                        val finishing = !set.done
                        haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                        Store.change { changeSet(exercise.id, set.id) { it.copy(done = finishing) } }
                        val wait = exercise.rest ?: Store.data.settings.restSeconds
                        if (finishing && wait > 0) { ask(); rest(Moment.now() + wait) }
                    }
                } }
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    FlatButton("Add exercise", Modifier.fillMaxWidth(), "plus") { choosing = true }
                    FlatButton("Discard workout", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { discarding = true }
                }
            }
        }
        restEnds?.let { end ->
            val left = maxOf(0, Math.ceil(end - now).toInt())
            Row(Modifier.align(Alignment.BottomCenter).padding(16.dp, 8.dp).fillMaxWidth().box(theme.card, theme.outline, CircleShape).height(66.dp).padding(start = 22.dp, end = 10.dp),
                Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Icon("timer", 26.dp, theme.ink)
                T(if (left == 0) "Go" else "%d:%02d".format(left / 60, left % 60), Type.title, modifier = Modifier.weight(1f))
                Box(Modifier.tap { rest(maxOf(end, Moment.now()) + 15) }.heightIn(min = 44.dp).padding(horizontal = 8.dp), Alignment.Center) { T("+15 s", Type.subMedium) }
                FlatButton(if (left == 0) "Close" else "Skip", Modifier.width(84.dp)) { Reminders.cancelRest(context); restEnds = null }
            }
        }
    }
    if (choosing) Sheet({ choosing = false }) { LibrarySheet { names -> Store.change { addExercises(names) } } }
    detail?.let { Sheet({ detail = null }) { ExerciseDetail(it) } }
    if (discarding) Ask("Discard this workout?", "The sets you've ticked won't be kept.", "Discard", { discarding = false }) { Store.change { copy(activeWorkout = null) }; leave() }
}

@Composable
private fun Stats(log: WorkoutLog, now: Double) {
    val theme = LocalTheme.current
    val trained = log.exercises.filter { e -> e.sets.any { it.done } }.mapNotNull { Library.find(it.name) }
    val main = trained.map { it.muscle }.toSet(); val also = trained.flatMap { it.also }.toSet()
    val s = maxOf(0, (now - log.start).toInt())
    Row(Modifier.padding(20.dp, 4.dp, 20.dp, 12.dp)) {
        @Composable fun stat(label: String, value: String, color: Color = theme.ink) = Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { T(label, Type.foot, theme.secondary); T(value, Type.headline, color, lines = 1) }
        stat("Duration", if (s < 60) "${s}s" else if (s < 3600) "${s / 60}min ${s % 60}s" else "${s / 3600}h ${s / 60 % 60}min", theme.accentText)
        stat("Volume", "${big(log.volume.toInt())} lbs")
        stat("Sets", "${log.doneSets}")
        BodyFigure(main, also, Modifier.height(46.dp)); Spacer(Modifier.width(6.dp)); BodyFigure(main, also, Modifier.height(46.dp), back = true)
    }
}

@Composable
private fun Section(exercise: ExerciseLog, index: Int, last: Int, open: () -> Unit, tick: (SetLog) -> Unit) {
    val theme = LocalTheme.current
    val before = remember(exercise.name) { Store.data.lastSets(exercise.name) }
    var noting by remember { mutableStateOf(!exercise.note.isNullOrEmpty()) }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).tap(scale = 0.98f, action = open), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                ExerciseThumb(exercise.name); T(exercise.name, Type.section, theme.accentText)
            }
            Options("Options for ${exercise.name}", "dots") { item ->
                if (index > 0) item("Move up") { Store.change { changeWorkout { it.copy(exercises = it.exercises.moved(index, -1)) } } }
                if (index < last) item("Move down") { Store.change { changeWorkout { it.copy(exercises = it.exercises.moved(index, 1)) } } }
                item("Remove exercise") { Store.change { changeWorkout { log -> log.copy(exercises = log.exercises.filter { it.id != exercise.id }) } } }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            RestMenu(exercise.rest ?: Store.data.settings.restSeconds) { Store.change { setRest(it, exercise) } }
            SmallChip("note", "Note") { noting = true }
        }
        if (noting) Input(exercise.note.orEmpty(), { new -> Store.change { changeExercise(exercise.id) { it.copy(note = new) } } }, "Add a note", "Note", Type.body)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            @Composable fun head(text: String, modifier: Modifier) = T(text, Type.foot, theme.secondary, modifier, 1, TextAlign.Center)
            head("SET", Modifier.width(36.dp)); head("PREVIOUS", Modifier.weight(1f)); head("LBS", Modifier.width(74.dp)); head("REPS", Modifier.width(62.dp)); Spacer(Modifier.width(36.dp))
        }
        Column { exercise.sets.forEachIndexed { i, set -> key(set.id) { SetRow(exercise, i, set, before.getOrNull(i)) { tick(set) } } } }
        FlatButton("Add set", Modifier.fillMaxWidth(), "plus", quiet = true) {
            Store.change { changeExercise(exercise.id) { e -> e.copy(sets = e.sets + (e.sets.lastOrNull() ?: SetLog()).copy(id = newId(), done = false)) } }
        }
    }
}

@Composable
private fun SetRow(exercise: ExerciseLog, i: Int, set: SetLog, last: SetLog?, tick: () -> Unit) {
    val theme = LocalTheme.current
    val shape = RoundedCornerShape(12.dp)
    val lit by animateColorAsState(theme.doneFill.copy(alpha = if (!set.done) 0f else if (theme.isDark) 0.16f else if (theme.flat) 0.12f else 0.45f), label = "lit")
    // Numbers carried over from last time stay grey until you change or tick them.
    val carried = !set.done && (if (last != null) last.weight == set.weight && last.reps == set.reps else set.weight == 0.0 && set.reps == 0)
    val style = Type.headline.copy(textAlign = TextAlign.Center)
    var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().drawWithContent {
        // Finished sets light up across the whole row.
        drawRect(lit, Offset(-20.dp.toPx(), 0f), Size(size.width + 40.dp.toPx(), size.height)); drawContent()
    }.padding(vertical = 4.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Box {
            Box(Modifier.tap("Set ${i + 1}, options") { menu = true }.size(36.dp).background(if (theme.isDark) theme.card else if (theme.flat) theme.surface else theme.highlight, shape), Alignment.Center) { T("${i + 1}", Type.headline) }
            DropdownMenu(menu, { menu = false }) { DropdownMenuItem({ T("Remove set") }, { menu = false; Store.change { changeExercise(exercise.id) { e -> e.copy(sets = e.sets.filter { it.id != set.id }) } } }) }
        }
        T(if (last == null) "-" else "${num(last.weight)}lbs x ${last.reps}", Type.sub, theme.secondary, Modifier.weight(1f), 1, TextAlign.Center)
        @Composable fun box(width: Dp, content: @Composable () -> Unit) = Box(Modifier.size(width, 36.dp).box(theme.surface, theme.outline, shape).graphicsLayer { alpha = if (carried) 0.55f else 1f }.padding(horizontal = 6.dp), Alignment.Center) { content() }
        box(74.dp) { NumberInput(set.weight, "Weight, set ${i + 1}", { new -> Store.change { changeSet(exercise.id, set.id) { it.copy(weight = new) } } }, Modifier.fillMaxWidth(), style) }
        box(62.dp) { NumberInput(set.reps.toDouble(), "Reps, set ${i + 1}", { new -> Store.change { changeSet(exercise.id, set.id) { it.copy(reps = new.toInt()) } } }, Modifier.fillMaxWidth(), style, decimals = false) }
        val fill by animateFloatAsState(if (set.done) 1f else 0f, tween(220), label = "set")
        Box(Modifier.tap(if (set.done) "Set ${i + 1} done" else "Finish set ${i + 1}", 0.85f, action = tick).size(36.dp)
            .box(if (set.done) theme.doneFill else if (theme.isDark) theme.card else theme.surface, if (set.done) theme.actionOutline else if (theme.isDark) theme.card else theme.outline, shape), Alignment.Center) {
            if (!set.done) Check(1f, theme.notTaken, 2.6.dp, Modifier.size(18.dp, 15.dp)) else Check(fill, theme.onAction, 3.dp, Modifier.size(18.dp, 15.dp))
        }
    }
}

// The library

/** Give it [add] to pick exercises, or leave it out to just look around. */
@Composable
fun LibrarySheet(add: ((List<String>) -> Unit)? = null) {
    val theme = LocalTheme.current
    val close = LocalClose.current
    var text by remember { mutableStateOf("") }
    var muscle by remember { mutableStateOf<String?>(null) }
    var gear by remember { mutableStateOf<String?>(null) }
    var picked by remember { mutableStateOf(emptyList<String>()) }
    var detail by remember { mutableStateOf<String?>(null) }
    var ready by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { withContext(Dispatchers.IO) { Library.all }; ready = true }
    val query = text.trim()
    val filtering = query.isNotEmpty() || muscle != null || gear != null
    val found = remember(query, muscle, gear, ready) { if (filtering && ready) Library.search(query, muscle, gear) else emptyList() }
    val recent = remember { Store.data.recentExercises }
    fun toggle(name: String) { picked = if (name in picked) picked - name else picked + name }

    Box(Modifier.fillMaxSize()) {
        Column {
            SheetTop(if (add == null) "Exercise library" else "Add exercises")
            Column(Modifier.padding(20.dp, 14.dp, 20.dp, 10.dp), Arrangement.spacedBy(12.dp)) {
                SearchBox("Search exercises", text, { text = it })
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Filter("All equipment", if (ready) Library.gear else emptyList(), gear, Modifier.weight(1f)) { gear = it }
                    Filter("All muscles", if (ready) Library.muscles else emptyList(), muscle, Modifier.weight(1f)) { muscle = it }
                }
            }
            LazyColumn(Modifier.fillMaxSize().imePadding(), contentPadding = PaddingValues(20.dp, 0.dp, 20.dp, 110.dp)) {
                fun rows(title: String, names: List<String>, prefix: String) {
                    if (names.isEmpty()) return
                    item("$prefix-title") { T(title, Type.subMedium, theme.secondary, Modifier.padding(top = 16.dp, bottom = 4.dp)) }
                    items(names, { "$prefix-$it" }) { name -> LibraryRow(name, name in picked, add != null, { if (add == null) detail = name else toggle(name) }) { detail = name } }
                }
                if (!ready) return@LazyColumn
                if (filtering) {
                    // Anything the library doesn't have can still be added by name.
                    if (add != null && query.isNotEmpty() && Library.find(query) == null) item("own") {
                        Row(Modifier.fillMaxWidth().tap(scale = 0.97f) { toggle(query) }.heightIn(min = 56.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                            Box(Modifier.size(46.dp), Alignment.Center) { Icon(if (query in picked) "check" else "plus", 20.dp, theme.ink) }
                            Column { T("Create \u201C$query\u201D", Type.headline); T(if (found.isEmpty()) "It's not in the library" else "If it's not in the list below", Type.foot, theme.secondary) }
                        }
                    }
                    rows(if (found.size == 1) "1 exercise" else "${found.size} exercises", found.map { it.name }, "found")
                } else {
                    rows("Recent", recent, "recent"); rows("Popular", Library.all.filter { it.top }.map { it.name }, "top"); rows("Everything else", Library.all.filter { !it.top }.map { it.name }, "all")
                }
            }
        }
        if (add != null && picked.isNotEmpty()) FlatButton(if (picked.size == 1) "Add 1 exercise" else "Add ${picked.size} exercises",
            Modifier.align(Alignment.BottomCenter).imePadding().navigationBarsPadding().padding(20.dp, 8.dp).fillMaxWidth()) { add(picked); close() }
    }
    detail?.let { Sheet({ detail = null }) { ExerciseDetail(it) } }
}

@Composable
private fun Filter(all: String, options: List<String>, value: String?, modifier: Modifier, change: (String?) -> Unit) {
    val theme = LocalTheme.current
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        Box(Modifier.fillMaxWidth().tap { open = true }.box(if (value == null) theme.quietButton else theme.action, theme.quietOutline, CircleShape).height(44.dp), Alignment.Center) {
            T(value ?: all, Type.subMedium, if (value == null) theme.ink else theme.onAction, lines = 1)
        }
        DropdownMenu(open, { open = false }) {
            DropdownMenuItem({ T(all) }, { open = false; change(null) })
            for (option in options) DropdownMenuItem({ T(option) }, { open = false; change(option) })
        }
    }
}

@Composable
private fun LibraryRow(name: String, on: Boolean, picking: Boolean, tap: () -> Unit, about: () -> Unit) {
    val theme = LocalTheme.current
    Row(verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f).semantics { selected = on }.tap(scale = 0.97f, action = tap).heightIn(min = 60.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Box {
                ExerciseThumb(name, 50.dp)
                if (on) Box(Modifier.size(50.dp).box(theme.action, theme.actionOutline, CircleShape), Alignment.Center) { Icon("check", 22.dp, theme.onAction) }
            }
            Column { T(name, Type.headline); T(Library.find(name)?.muscle ?: "Your own", Type.foot, theme.secondary) }
        }
        if (picking) IconButton("info", "About $name", 20.dp, theme.secondary, about)
    }
}

/** The round picture next to an exercise: yours, the drawing, or the muscle it works. */
@Composable
fun ExerciseThumb(name: String, size: Dp = 46.dp) {
    val theme = LocalTheme.current
    val context = LocalContext.current
    val picture by produceState<ImageBitmap?>(null, name, Pictures.version) { value = withContext(Dispatchers.IO) { Pictures.thumb(context, name)?.asImageBitmap() } }
    val exercise = remember(name) { Library.find(name) }
    Box(Modifier.size(size).box(Color.White, theme.outline, CircleShape), Alignment.Center) {
        val now = picture
        if (now != null) Image(now, null, Modifier.fillMaxSize().clip(CircleShape), contentScale = ContentScale.Crop)
        else if (exercise != null) BodyFigure(setOf(exercise.muscle), exercise.also.toSet(), Modifier.fillMaxHeight().padding(vertical = size * 0.09f), BodyFigureParts.isBack(exercise.muscle), drawing = true)
        else Box(Modifier.fillMaxSize().background(theme.highlight), Alignment.Center) { Icon("dumbbell", size * 0.5f, theme.onHighlight) }
    }
}

@Composable
fun ExerciseDetail(name: String) {
    val theme = LocalTheme.current
    val context = LocalContext.current
    val exercise = remember(name) { Library.find(name) }
    val own = remember(name, Pictures.version) { Pictures.own(context, name)?.asImageBitmap() }
    val frames = remember(name) { if (exercise == null) emptyList() else (0 until minOf(2, exercise.pics)).mapNotNull { Pictures.builtIn(exercise, it)?.asImageBitmap() } }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri -> if (uri != null) Pictures.set(context, name, uri) }
    Column(Modifier.fillMaxSize()) {
        SheetTop("Exercise")
        Column(Modifier.scrolls().navigationBarsPadding().padding(24.dp), Arrangement.spacedBy(24.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                val shape = RoundedCornerShape(28.dp)
                val frame = Modifier.fillMaxWidth().heightIn(max = 280.dp).box(Color.White, theme.outline, shape)
                if (own != null) Image(own, null, frame, contentScale = ContentScale.Fit)
                else if (frames.isNotEmpty()) {
                    // Swaps between the start and end position.
                    var end by remember { mutableStateOf(false) }
                    LaunchedEffect(Unit) { while (frames.size > 1) { delay(1100); end = !end } }
                    val share by animateFloatAsState(if (end) 1f else 0f, tween(350), label = "frame")
                    Box(frame, Alignment.Center) {
                        Image(frames[0], null, contentScale = ContentScale.Fit)
                        if (frames.size > 1) Image(frames[1], null, Modifier.graphicsLayer { alpha = share }, contentScale = ContentScale.Fit)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    FlatButton(if (own == null) "Use my own picture" else "Change picture", Modifier.weight(1f), quiet = true, height = 42.dp) { pick.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
                    if (own != null) FlatButton("Remove", Modifier.width(110.dp), quiet = true, height = 42.dp) { Pictures.set(context, name, null) }
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { T(name, Type.big); if (exercise != null) T(exercise.gear, color = theme.secondary) }
            if (exercise != null) Row(horizontalArrangement = Arrangement.spacedBy(24.dp), verticalAlignment = Alignment.CenterVertically) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    BodyFigure(setOf(exercise.muscle), exercise.also.toSet(), Modifier.height(150.dp)); BodyFigure(setOf(exercise.muscle), exercise.also.toSet(), Modifier.height(150.dp), back = true)
                }
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column { T("Main muscle", Type.foot, theme.secondary); T(exercise.muscle, Type.headline) }
                    if (exercise.also.isNotEmpty()) Column { T("Also works", Type.foot, theme.secondary); T(exercise.also.joinToString(), Type.headline) }
                }
            }
            val last = Store.data.lastSets(name)
            if (last.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { T("Last time", Type.section); T(last.joinToString { "${num(it.weight)} lb x ${it.reps}" }) }
            if (exercise != null && exercise.how.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                T("How to do it", Type.section)
                exercise.how.forEachIndexed { i, step -> Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { T("${i + 1}", Type.headline, modifier = Modifier.width(22.dp)); T(step) } }
            }
        }
    }
}

// The body with the trained muscles coloured in

object BodyFigureParts {
    class Part(val muscle: String?, val x: Float, val y: Float, val w: Float, val h: Float, val turn: Float = 0f, val single: Boolean = false)
    fun isBack(muscle: String) = muscle in setOf("Traps", "Upper back", "Lats", "Lower back", "Triceps", "Glutes", "Hamstrings", "Calves")
    private val shared = listOf(
        Part(null, 50f, 13f, 18f, 23f, single = true), Part("Neck", 50f, 27f, 13f, 13f, single = true), Part("Shoulders", 25f, 46f, 20f, 21f, 25f),
        Part("Forearms", 11f, 97f, 12f, 33f, 9f), Part(null, 6.5f, 119f, 9f, 14f, 8f), Part(null, 36f, 213f, 15f, 9f, -6f))
    val front = shared + listOf(
        Part("Traps", 39f, 35f, 22f, 9f, -22f), Part("Abductors", 30f, 113f, 13f, 24f, 8f), Part("Abs", 36f, 84f, 14f, 38f, -6f), Part("Abs", 50f, 86f, 22f, 44f, single = true),
        Part("Chest", 39f, 53f, 24f, 21f, -5f), Part("Biceps", 18f, 70f, 14.5f, 31f, 9f), Part("Adductors", 45f, 126f, 12f, 34f, -5f), Part("Quads", 35f, 140f, 21f, 58f, 2f), Part("Calves", 35.5f, 189f, 15f, 48f))
    val back = shared + listOf(
        Part("Lower back", 50f, 95f, 26f, 27f, single = true), Part("Lats", 37f, 78f, 21f, 38f, -9f), Part("Upper back", 40f, 59f, 21f, 20f, -6f), Part("Traps", 43f, 43f, 16f, 26f, -14f),
        Part("Triceps", 18f, 70f, 14.5f, 31f, 9f), Part("Hamstrings", 36f, 147f, 21f, 48f, 2f), Part("Glutes", 39f, 115f, 23f, 24f), Part("Calves", 35.5f, 189f, 16f, 47f))
}

@Composable
fun BodyFigure(main: Set<String>, also: Set<String>, modifier: Modifier, back: Boolean = false, /** Grey and red like the exercise drawings, whatever the theme. */ drawing: Boolean = false) {
    val theme = LocalTheme.current
    val strong = if (drawing) Color(0xFFF03A3A) else if (theme.isDark) theme.action else theme.ink
    val plain = if (drawing) Color(0xFFBCC3CD) else theme.notTaken
    val edge = if (drawing) Color.White else theme.background
    Canvas(modifier.aspectRatio(100f / 220f, matchHeightConstraintsFirst = true)) {
        scale(size.height / 220f, Offset.Zero) {
            for (part in if (back) BodyFigureParts.back else BodyFigureParts.front) for (mirrored in if (part.single) listOf(false) else listOf(false, true)) {
                val color = if (part.muscle in main) strong else if (part.muscle in also) strong.copy(alpha = 0.5f) else plain
                translate(if (mirrored) 100 - part.x else part.x, part.y) {
                    rotate(if (mirrored) -part.turn else part.turn, Offset.Zero) {
                        val at = Offset(-part.w / 2, -part.h / 2); val box = Size(part.w, part.h); val round = CornerRadius(minOf(part.w, part.h) / 2)
                        drawRoundRect(edge, at, box, round); drawRoundRect(color, at, box, round); drawRoundRect(edge, at, box, round, Stroke(1.6f))
                    }
                }
            }
        }
    }
}
