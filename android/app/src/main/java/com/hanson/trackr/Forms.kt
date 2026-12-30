package com.hanson.trackr

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import java.time.format.DateTimeFormatter
import java.util.Locale

val LocalClose = staticCompositionLocalOf<() -> Unit> { {} }

/** A screen that slides up from the bottom. */
@Composable
fun Sheet(onClose: () -> Unit, content: @Composable () -> Unit) {
    val theme = LocalTheme.current
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    ModalBottomSheet(
        onClose, sheetState = state, containerColor = theme.background, contentColor = theme.ink, dragHandle = null,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp), tonalElevation = 0.dp, contentWindowInsets = { WindowInsets(0) },
    ) {
        CompositionLocalProvider(LocalClose provides { scope.launch { state.hide() }.invokeOnCompletion { onClose() } }) {
            Box(Modifier.fillMaxWidth().fillMaxHeight(0.93f)) { content() }
        }
    }
}

/** The frame every add and edit screen uses. */
@Composable
fun SheetFrame(title: String, saveLabel: String, canSave: Boolean = true, save: () -> Unit, delete: (() -> Unit)? = null,
               /** Asks before deleting when there's more to lose than the one thing. */
               deleteNote: String? = null, content: @Composable ColumnScope.() -> Unit) {
    val close = LocalClose.current
    var asking by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(14.dp, 14.dp, 14.dp, 0.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton("close", "Close", 20.dp, action = close)
            Box(Modifier.weight(1f), Alignment.Center) { T(title, Type.headline) }
            if (delete != null) IconButton("trash", "Delete", 22.dp) { if (deleteNote != null) asking = true else { delete(); close() } }
            else Spacer(Modifier.size(44.dp))
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).imePadding().navigationBarsPadding().padding(20.dp),
            Arrangement.spacedBy(20.dp)) {
            content()
            FlatButton(saveLabel, Modifier.fillMaxWidth(), enabled = canSave) { save(); close() }
        }
    }
    if (asking && delete != null) Ask("Delete it?", deleteNote.orEmpty(), "Delete", { asking = false }) { delete(); close() }
}

@Composable
fun Ask(title: String, text: String, yes: String, close: () -> Unit, action: () -> Unit) {
    val theme = LocalTheme.current
    AlertDialog(close, {
        TextButton({ close(); action() }) { T(yes, Type.headline, if (theme.isDark) theme.urgent else androidx.compose.ui.graphics.Color(0xFFC42B2B)) }
    }, dismissButton = { TextButton(close) { T("Cancel", Type.headline, theme.ink) } },
        title = { T(title, Type.section) }, text = { T(text, Type.body, theme.secondary) })
}

/** Asks to show notifications, the first time something needs them. */
@Composable
fun rememberNotificationAsk(): () -> Unit {
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {}
    return { if (Build.VERSION.SDK_INT >= 33) launcher.launch(Manifest.permission.POST_NOTIFICATIONS) }
}

/** Whether to be reminded, how early, and whether it rings. */
@Composable
fun NudgeRows(remind: Boolean, nudge: Nudge?, change: (Boolean, Nudge?) -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
    val now = nudge ?: Nudge()
    Toggle("Remind me", remind) { change(it, nudge) }
    if (!remind) return@Column
    Choices(Nudge.choices.map { it to Nudge.label(it) }, now.before) { change(true, now.copy(before = it)) }
    Choices(listOf(false to "Notification", true to "Alarm"), now.alarm) { change(true, now.copy(alarm = it)) }
    Note(if (now.alarm) "Rings with your phone's alarm sound until you stop or snooze it." else "A normal notification.")
}

// Add

enum class Kind(val icon: String) { Task("today"), Routine("repeat"), Food("apple"), Medicine("pill"), Workout("dumbbell") }

@Composable
fun AddSheet(first: Kind) {
    val theme = LocalTheme.current
    var kind by remember { mutableStateOf(first) }
    Column {
        Row(Modifier.padding(16.dp, 20.dp, 16.dp, 0.dp), Arrangement.spacedBy(4.dp)) {
            for (item in Kind.entries) {
                if (item == Kind.Medicine && !Store.data.settings.showMedicine) continue
                if (item == Kind.Food && !Store.data.settings.showNutrition) continue
                if (item == Kind.Workout && !Store.data.settings.showWorkouts) continue
                val on = item == kind
                Column(
                    Modifier.weight(1f).semantics { selected = on }.tap { kind = item }
                        .then(if (on) Modifier.box(theme.action, theme.actionOutline, RoundedCornerShape(20.dp)) else Modifier).height(62.dp),
                    Arrangement.spacedBy(7.dp, Alignment.CenterVertically), Alignment.CenterHorizontally,
                ) {
                    Icon(item.icon, 26.dp, if (on) theme.onAction else theme.ink)
                    T(item.name, Type.foot, if (on) theme.onAction else theme.ink)
                }
            }
        }
        key(kind) {
            when (kind) {
                Kind.Task -> ItemForm(remember { PlanItem(day = Store.today) })
                Kind.Routine -> RoutineForm(remember { DayRoutine() })
                Kind.Food -> FoodPicker(remember { Store.foodDay ?: Store.today }, Meal.at(Store.now.hour))
                Kind.Medicine -> MedicineForm(remember { Medicine() })
                Kind.Workout -> WorkoutForm(remember { WorkoutRoutine() })
            }
        }
    }
}

/** Opens the right form for a line on the Today screen. */
@Composable
fun EditSheet(row: DayRow) {
    when (val from = row.source) {
        is DayRow.Source.Item -> remember { Store.data.items.firstOrNull { it.id == from.id } }?.let { ItemForm(it) }
        is DayRow.Source.Dose -> remember { Store.data.medicines.firstOrNull { it.id == from.id } }?.let { MedicineForm(it) }
        is DayRow.Source.Workout -> remember { Store.data.routines.firstOrNull { it.id == from.id } }?.let { WorkoutForm(it) }
    }
}

// Forms

@Composable
fun ItemForm(start: PlanItem) {
    var item by remember { mutableStateOf(start) }
    var new by remember { mutableStateOf<DayRoutine?>(null) }
    val exists = remember { Store.data.items.any { it.id == start.id } }
    val ask = rememberNotificationAsk()

    SheetFrame(
        if (exists) "Edit task" else "New task", if (exists) "Save" else "Add task",
        canSave = item.title.isNotBlank() && new?.weekdays?.isEmpty() != true,
        delete = if (exists) ({ Store.change { copy(items = items.filter { it.id != item.id }) } }) else null,
        save = {
            var saved = item.copy(title = item.title.trim(), note = item.note.trim(), remind = item.remind && item.minutes != null)
            Store.change {
                val routine = new?.let { it.copy(name = it.name.trim().ifEmpty { Day.list(it.weekdays) }) }
                if (routine != null) saved = saved.copy(routine = routine.id)
                (if (routine != null) copy(dayRoutines = dayRoutines + routine) else this).save(saved)
            }
            if (saved.remind) ask()
        },
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Field("Name", "Finish the lab report", item.title) { item = item.copy(title = it) }
            if (!exists) KnownRow(item.title) { item = item.copy(title = it.title, note = it.note, minutes = it.minutes, remind = it.minutes != null, priority = it.priority) }
        }
        Field("Note (optional)", "Bring the textbook", item.note) { item = item.copy(note = it) }
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            T("Priority", Type.headline)
            Choices(listOf(null to "None", 1 to "Low", 2 to "Medium", 3 to "High"), item.priority) { item = item.copy(priority = it) }
        }
        RepeatRow(item, new) { a, b -> item = a; new = b }
        if (item.routine == null && new == null) DateRow("Day", item.day) { item = item.copy(day = it) }
        Column {
            Toggle("Set a time", item.minutes != null) { item = item.copy(minutes = if (it) 9 * 60 else null, remind = it) }
            item.minutes?.let { time ->
                TimeRow("Time", time) { item = item.copy(minutes = it) }
                NudgeRows(item.remind, item.nudge) { remind, nudge -> item = item.copy(remind = remind, nudge = nudge) }
            }
        }
    }
}

/** Once, or in one of your routines. */
@Composable
private fun RepeatRow(item: PlanItem, new: DayRoutine?, change: (PlanItem, DayRoutine?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val routine = Store.data.routineOf(item)
    val label = if (new != null) "New routine" else routine?.name ?: "Never"
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            T("Repeats", Type.headline, modifier = Modifier.weight(1f))
            Box {
                Chip(label, "Repeats, $label", "down") { open = true }
                DropdownMenu(open, { open = false }) {
                    fun pick(a: PlanItem, b: DayRoutine?) { change(a, b); open = false }
                    DropdownMenuItem({ T("Never") }, { pick(item.copy(routine = null, day = maxOf(item.day, Store.today)), null) })
                    for (one in Store.data.dayRoutines) DropdownMenuItem({ T("${one.name}, ${Day.list(one.weekdays)}") }, { pick(item.copy(routine = one.id), null) })
                    DropdownMenuItem({ T("New routine") }, { pick(item.copy(routine = null), DayRoutine()) })
                }
            }
        }
        if (new != null) {
            Field("Routine name", "Morning", new.name) { change(item, new.copy(name = it)) }
            WeekdayPicker(new.weekdays) { change(item, new.copy(weekdays = it)) }
        }
        Note(when {
            new != null -> if (new.weekdays.isEmpty()) "Pick at least one day." else "Comes back: ${soft(Day.list(new.weekdays))}."
            routine != null -> "Comes back with this routine: ${soft(Day.list(routine.weekdays))}."
            else -> "Just for its day. To repeat it, put it in a routine."
        })
    }
}

/** "every day", but "Mon, Wed" keeps its capitals. */
private fun soft(days: String) = if (days in setOf("Every day", "Weekdays", "Weekends")) days.lowercase() else days

@Composable
fun MedicineForm(start: Medicine, showsList: Boolean = true) {
    var medicine by remember { mutableStateOf(start) }
    val exists = remember { Store.data.medicines.any { it.id == start.id } }
    val ask = rememberNotificationAsk()
    SheetFrame(
        if (exists) "Edit medicine" else "New medicine", if (exists) "Save" else "Add medicine", canSave = medicine.name.isNotBlank(),
        delete = if (exists) ({ Store.change { deleteMedicine(medicine.id) } }) else null,
        save = {
            Store.change { save(medicine.copy(name = medicine.name.trim(), dose = medicine.dose.trim(), times = medicine.times.distinct().sorted()), Store.today) }
            if (medicine.remind) ask()
        },
    ) {
        if (showsList && !exists && Store.data.medicines.isNotEmpty()) {
            MedicineList()
            SectionTitle("Add another")
        }
        Field("Name", "Medicine name", medicine.name) { medicine = medicine.copy(name = it) }
        Field("Dose", "1 capsule", medicine.dose) { medicine = medicine.copy(dose = it) }
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            T("Every day at", Type.headline)
            medicine.times.forEachIndexed { i, time ->
                TimeRow("Time ${i + 1}", time, extra = {
                    if (medicine.times.size > 1) IconButton("close", "Remove time ${i + 1}", 16.dp) { medicine = medicine.copy(times = medicine.times.filterIndexed { n, _ -> n != i }) }
                }) { new -> medicine = medicine.copy(times = medicine.times.mapIndexed { n, old -> if (n == i) new else old }) }
            }
            if (medicine.times.size < 6) FlatButton("Add a time", Modifier.fillMaxWidth().padding(top = 6.dp), quiet = true, height = 44.dp) {
                medicine = medicine.copy(times = medicine.times + minOf(23 * 60, medicine.times.last() + 240))
            }
        }
        Column {
            NudgeRows(medicine.remind, medicine.nudge) { remind, nudge -> medicine = medicine.copy(remind = remind, nudge = nudge) }
            Note("For medicine that really matters, keep a second reminder somewhere else too.", Modifier.padding(top = 8.dp))
        }
    }
}

/** The medicines you already have, to change or delete. */
@Composable
private fun MedicineList() {
    val theme = LocalTheme.current
    var editing by remember { mutableStateOf<Medicine?>(null) }
    var deleting by remember { mutableStateOf<Medicine?>(null) }
    Column {
        SectionTitle("Your medicines", "${Store.data.medicines.size}")
        for (medicine in Store.data.medicines) key(medicine.id) {
            Row(Modifier.heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.weight(1f).tap(scale = 0.98f) { editing = medicine }, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                    Icon("pill", 26.dp, theme.listIcon)
                    Column {
                        T(medicine.name, Type.headline)
                        val times = medicine.times.sorted().map { timeText(it) }
                        T((listOf(medicine.dose) + times).filter { it.isNotEmpty() }.joinToString(), Type.foot, theme.secondary)
                    }
                }
                Options("Options for ${medicine.name}", "dots") { item ->
                    item("Edit") { editing = medicine }
                    item("Delete") { deleting = medicine }
                }
            }
            Line()
        }
    }
    editing?.let { one -> Sheet({ editing = null }) { MedicineForm(one) } }
    deleting?.let { AskDelete(it) { deleting = null } }
}

/** Asks first, because a medicine takes its reminders with it. */
@Composable
fun AskDelete(medicine: Medicine, close: () -> Unit) = Ask(
    "Delete ${medicine.name}?", if (medicine.times.size > 1) "All ${medicine.times.size} of its times and reminders go too." else "Its reminder goes too.", "Delete", close,
) { Store.change { deleteMedicine(medicine.id) } }

// Planning and routines

/** One line to type a task into. Return adds it and keeps the keyboard up for the next one. */
@Composable
fun QuickAdd(prompt: String, text: String, change: (String) -> Unit, add: () -> Unit) {
    val theme = LocalTheme.current
    Row(Modifier.fillMaxWidth().box(theme.surface, theme.outline, RoundedCornerShape(18.dp)).heightIn(min = 48.dp).padding(start = 16.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Input(text, change, prompt, prompt, Type.headline, Modifier.weight(1f), ImeAction.Next) { add() }
        Box(Modifier.size(44.dp).graphicsLayer { alpha = if (text.isBlank()) 0.35f else 1f }.tap("Add it", enabled = text.isNotBlank(), action = add), Alignment.Center) {
            Box(Modifier.size(30.dp).box(theme.action, theme.actionOutline, CircleShape), Alignment.Center) { Icon("plus", 18.dp, theme.onAction) }
        }
    }
}

/** Tasks from before, to tap instead of typing. Holding one offers to forget it. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun KnownRow(text: String, without: List<String> = emptyList(), pick: (KnownTask) -> Unit) {
    val known = Store.data.suggestions(text, without)
    if (known.isEmpty()) return
    val theme = LocalTheme.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Note("Added before")
        Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp)) {
            for (task in known) key(task.key) {
                var asking by remember { mutableStateOf(false) }
                Box {
                    Box(Modifier.box(theme.quietButton, theme.quietOutline, CircleShape)
                        .combinedClickable(onLongClick = { asking = true }, onLongClickLabel = "Forget this task") { pick(task) }
                        .heightIn(min = 36.dp).padding(horizontal = 14.dp), Alignment.Center) { T(task.title, Type.subMedium, theme.ink, lines = 1) }
                    DropdownMenu(asking, { asking = false }) {
                        DropdownMenuItem({ T("Forget this task") }, { asking = false; Store.change { forget(task) } })
                    }
                }
            }
        }
    }
}

/** Opens every morning from the reminder: add what's extra today, see what the routines already hold. */
@Composable
fun PlanSheet() {
    val theme = LocalTheme.current
    var text by remember { mutableStateOf("") }
    var editing by remember { mutableStateOf<PlanItem?>(null) }
    val data = Store.data
    val today = Store.today
    val extra = data.items.filter { it.routine == null && it.day == today }
    val left = data.unfinished(today)
    val rows = data.rows(Store.date)
    val rest = rows.filter { row -> extra.none { it.id == row.id } }

    SheetFrame("Plan your day", "Done", save = { Store.change { plan(text, today) } }) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            QuickAdd("Add a task for today", text, { text = it }) { Store.change { plan(text, today) }; text = "" }
            Spacer(Modifier.height(4.dp))
            KnownRow(text, rows.map { it.title }) { Store.change { plan(it.title, today) }; text = "" }
            for (item in extra) key(item.id) {
                PlanLine(item.title, item.minutes?.let { timeText(it) }, "list", { editing = item }) {
                    IconButton("close", "Remove ${item.title}", 16.dp, theme.secondary) { Store.change { copy(items = items.filter { it.id != item.id }) } }
                }
            }
            Note("Just for today. Anything that should come back goes in a routine.", Modifier.padding(top = 6.dp))
        }
        if (left.isNotEmpty()) Column {
            SectionTitle("Didn't get done")
            for (item in left) key(item.id) {
                PlanLine(item.title, Day.date(item.day)?.format(DateTimeFormatter.ofPattern("EEEE, MMM d", Locale.US)), "list", { editing = item }) {
                    Chip("Do today", "Do ${item.title} today", height = 34.dp) { Store.change { copy(items = items.map { if (it.id == item.id) it.copy(day = today) else it }) } }
                }
            }
        }
        if (rest.isNotEmpty()) Column {
            SectionTitle("Already on today", tasks(rest.size))
            for (row in rest) PlanLine(row.title, listOfNotNull(row.minutes?.let { timeText(it) }, row.routine).joinToString(), row.icon, null) {}
        }
    }
    editing?.let { item -> Sheet({ editing = null }) { ItemForm(item) } }
}

@Composable
private fun PlanLine(title: String, detail: String?, icon: String, open: (() -> Unit)?, trailing: @Composable () -> Unit) {
    val theme = LocalTheme.current
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Row(Modifier.weight(1f).then(if (open != null) Modifier.tap(scale = 0.98f, action = open) else Modifier), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Icon(icon, 22.dp, theme.listIcon)
            Column { T(title, Type.headline, lines = 2); if (!detail.isNullOrEmpty()) T(detail, Type.foot, theme.secondary) }
        }
        trailing()
    }
}

/** All the routines, from the button at the top of Today. */
@Composable
fun RoutinesSheet() {
    val theme = LocalTheme.current
    var editing by remember { mutableStateOf<DayRoutine?>(null) }
    SheetFrame("Routines", "Done", save = {}) {
        T("A routine is a set of tasks that comes back on the days you pick. Medicine repeats by itself.", Type.sub, theme.secondary)
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (routine in Store.data.dayRoutines) {
                val list = Store.data.tasksIn(routine.id)
                Column(Modifier.fillMaxWidth().tap(scale = 0.97f) { editing = routine }
                    .box(if (theme.isDark || theme.flat) theme.card else theme.surface, if (theme.isDark) theme.card else theme.outline, RoundedCornerShape(20.dp)).padding(16.dp),
                    Arrangement.spacedBy(3.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        T(routine.name, Type.headline, modifier = Modifier.weight(1f)); T(Day.list(routine.weekdays), Type.foot, theme.secondary)
                    }
                    T(if (list.isEmpty()) "No tasks yet" else list.joinToString { it.title }, Type.foot, theme.secondary, lines = 2)
                }
            }
            FlatButton("New routine", Modifier.fillMaxWidth(), "plus", quiet = true, height = 44.dp) { editing = DayRoutine() }
        }
    }
    editing?.let { routine -> Sheet({ editing = null }) { RoutineForm(routine) } }
}

@Composable
fun RoutineForm(start: DayRoutine) {
    var routine by remember { mutableStateOf(start) }
    var list by remember { mutableStateOf(Store.data.tasksIn(start.id)) }
    var text by remember { mutableStateOf("") }
    val exists = remember { Store.data.dayRoutines.any { it.id == start.id } }
    val ask = rememberNotificationAsk()
    fun take() { if (text.isNotBlank()) list = list + PlanItem(title = text.trim(), day = Store.today); text = "" }

    SheetFrame(
        if (exists) "Edit routine" else "New routine", if (exists) "Save" else "Add routine",
        canSave = routine.name.isNotBlank() && routine.weekdays.isNotEmpty(),
        delete = if (exists) ({ Store.change { deleteRoutine(routine.id) } }) else null,
        deleteNote = if (list.isEmpty()) null else "Its ${if (list.size == 1) "task" else tasks(list.size)} will be deleted too.",
        save = {
            take()
            val saved = list.filter { it.title.isNotBlank() }
            Store.change { save(routine.copy(name = routine.name.trim()), saved) }
            if (saved.any { it.remind }) ask()
        },
    ) {
        Field("Name", "Morning", routine.name) { routine = routine.copy(name = it) }
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                T("Repeat on", Type.headline, modifier = Modifier.weight(1f)); Note(Day.list(routine.weekdays))
            }
            WeekdayPicker(routine.weekdays) { routine = routine.copy(weekdays = it) }
        }
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            T("Tasks", Type.headline)
            for (task in list) key(task.id) {
                RoutineLine(task, { new -> list = list.map { if (it.id == new.id) new else it } }) { list = list.filter { it.id != task.id } }
                Line()
            }
            Spacer(Modifier.height(2.dp))
            QuickAdd("Add a task", text, { text = it }) { take() }
            Spacer(Modifier.height(2.dp))
            KnownRow(text, list.map { it.title }) {
                list = list + PlanItem(title = it.title, note = it.note, day = Store.today, minutes = it.minutes, remind = it.minutes != null, priority = it.priority); text = ""
            }
        }
    }
}

@Composable
private fun RoutineLine(task: PlanItem, change: (PlanItem) -> Unit, remove: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(Modifier.heightIn(min = 46.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Input(task.title, { change(task.copy(title = it)) }, "Task", "Task name", Type.headline, Modifier.weight(1f))
        task.minutes?.let { time -> TimeValue(time, "Time for ${task.title}") { change(task.copy(minutes = it)) } }
        Box {
            IconButton("dots", "Options for ${task.title}", 20.dp) { open = true }
            DropdownMenu(open, { open = false }) {
                @Composable fun item(text: String, action: () -> Unit) = DropdownMenuItem({ T(text) }, { open = false; action() })
                if (task.minutes == null) item("Set a time") { change(task.copy(minutes = 9 * 60, remind = true)) }
                else {
                    item(if (task.remind) "Stop reminding me" else "Remind me") { change(task.copy(remind = !task.remind)) }
                    if (task.remind) {
                        val now = task.nudge ?: Nudge()
                        for (before in Nudge.choices) if (before != now.before) item("Remind me ${Nudge.label(before).replaceFirstChar { it.lowercase() }}") { change(task.copy(nudge = now.copy(before = before))) }
                        item(if (now.alarm) "Use a notification" else "Use a ringing alarm") { change(task.copy(nudge = now.copy(alarm = !now.alarm))) }
                    }
                    item("Remove the time") { change(task.copy(minutes = null, remind = false)) }
                }
                if (task.priority != 3) item("High priority") { change(task.copy(priority = 3)) }
                if (task.priority != null) item("No priority") { change(task.copy(priority = null)) }
                item("Remove") { remove() }
            }
        }
    }
}
