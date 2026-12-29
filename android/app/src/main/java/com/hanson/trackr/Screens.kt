package com.hanson.trackr

import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import java.time.format.DateTimeFormatter
import java.util.Locale

// Today

@Composable
fun TodayScreen() {
    val theme = LocalTheme.current
    var editing by remember { mutableStateOf<DayRow?>(null) }
    var routines by remember { mutableStateOf(false) }
    val rows = Store.data.rows(Store.date)
    val open = rows.filter { !it.isDone }
    val done = rows.filter { it.isDone }.sortedBy { it.doneAt }
    fun toggle(row: DayRow) = Store.change { toggle(row, Store.today) }

    LazyColumn(Modifier.fillMaxSize().statusBarsPadding(), contentPadding = PaddingValues(20.dp, 10.dp, 20.dp, 130.dp)) {
        item("title") {
            Row(Modifier.padding(bottom = 22.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton("edit", "Plan your day") { Store.planning = true }
                PageTitle("Today", Store.date.format(DateTimeFormatter.ofPattern("EEEE, MMM d", Locale.US)), Modifier.weight(1f))
                IconButton("repeat", "Routines") { routines = true }
            }
        }
        if (rows.isEmpty()) {
            item("empty") {
                Card {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        T("Nothing here yet", Type.big)
                        T("Tap + to add a task for today. Tasks that should come back go in a routine.")
                    }
                }
            }
            return@LazyColumn
        }
        item("progress") { DayProgress(done.size, rows.size); Spacer(Modifier.height(22.dp)) }
        item("next") {
            Card {
                val next = open.firstOrNull()
                if (next == null) Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { T("All done", Type.big); T("That's everything for today.") }
                else {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        val time = next.minutes
                        T(if (time == null) "Up next, any time" else if (time < Store.minutes) "Due since ${timeText(time)}" else "Up next at ${timeText(time)}", Type.subMedium)
                        T(next.title, Type.big)
                        if (next.note.isNotEmpty()) T(next.note)
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        val haptics = LocalHapticFeedback.current
                        FlatButton("Done", Modifier.weight(1f), "check") { haptics.performHapticFeedback(HapticFeedbackType.Confirm); toggle(next) }
                        FlatButton("Later", Modifier.width(86.dp), label = "Later, moves it an hour", quiet = true) { Store.change { later(next, Store.today, Store.minutes) } }
                    }
                }
            }
            Spacer(Modifier.height(if (open.size > 1) 16.dp else 22.dp))
        }
        items(open.drop(1), { it.id }) { row -> RowLine(row, row.id != open.last().id, Modifier.animateItem(), { editing = row }) { toggle(row) } }
        if (done.isNotEmpty()) {
            item("done") { Column(Modifier.animateItem().padding(top = if (open.size > 1) 22.dp else 0.dp, bottom = 4.dp)) { SectionTitle("Done", "${done.size} of ${rows.size}") } }
            items(done, { it.id }) { row -> RowLine(row, row.id != done.last().id, Modifier.animateItem(), { editing = row }) { toggle(row) } }
        }
    }
    if (routines) Sheet({ routines = false }) { RoutinesSheet() }
    editing?.let { row -> Sheet({ editing = null }) { EditSheet(row) } }
}

@Composable
private fun DayProgress(done: Int, total: Int) {
    val theme = LocalTheme.current
    Row(Modifier.fillMaxWidth().semantics { contentDescription = "$done of $total done" }, Arrangement.spacedBy(if (total > 12) 3.dp else 6.dp)) {
        repeat(total) { i ->
            Box(Modifier.weight(1f).height(9.dp).box(if (i < done) theme.action else theme.surface, if (i < done) theme.actionOutline else theme.outline, CircleShape))
        }
    }
}

@Composable
private fun RowLine(row: DayRow, line: Boolean, modifier: Modifier, open: () -> Unit, tick: () -> Unit) {
    val theme = LocalTheme.current
    Column(modifier) {
        Row(Modifier.heightIn(min = 54.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).tap(scale = 0.98f, action = open), Arrangement.spacedBy(13.dp), Alignment.CenterVertically) {
                Icon(row.icon, 23.dp, theme.listIcon)
                Column(Modifier.weight(1f), Arrangement.spacedBy(1.dp)) {
                    T(row.title, Type.headline, if (row.isDone) theme.secondary else theme.ink)
                    val caption = if (row.doneAt != null) timeText(Moment.minutes(row.doneAt))
                        else listOfNotNull(row.minutes?.let { timeText(it) }, row.routine).joinToString().ifEmpty { row.note }
                    if (caption.isNotEmpty()) T(caption, Type.foot, theme.secondary, lines = 1)
                }
                if (row.priority > 0 && !row.isDone) Box(Modifier.semantics { contentDescription = listOf("Low", "Medium", "High")[row.priority - 1] + " priority" }) {
                    Icon("flag", 18.dp, if (row.priority == 3) theme.urgent else theme.secondary.copy(alpha = if (row.priority == 1) 0.6f else 1f))
                }
            }
            Box(Modifier.offset(x = 10.dp)) { Tick(row.isDone, if (row.isDone) "Mark ${row.title} not done" else "Mark ${row.title} done", tick) }
        }
        if (line) Line()
    }
}

// Medicine and water

@Composable
fun HealthScreen(addMedicine: () -> Unit) = Page {
    val data = Store.data
    PageTitle("Health", "Today")
    if (data.settings.showMedicine) MedicinePart(addMedicine)
    if (data.settings.showWater) WaterRow()
}

@Composable
fun MedicinePart(addMedicine: () -> Unit) {
    val data = Store.data
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        val doses = data.doses(Store.date)
        SectionTitle("Medicine", if (doses.isEmpty()) null else "${doses.count { it.isDone }} of ${doses.size} taken")
        if (doses.isEmpty()) Card {
            T("Add what you take, and Trackr shows it here and on Today, and reminds you.")
            FlatButton("Add medicine", Modifier.fillMaxWidth(), "plus", action = addMedicine)
        } else Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
            for (group in doses.chunked(3)) Row(horizontalArrangement = Arrangement.spacedBy(36.dp)) { for (dose in group) PillDose(dose) }
            Note("Tap a pill for its name, or hold it to change or delete it.")
        }
    }
}

/** The pill says which medicine it is, the check under it logs it. */
@Composable
private fun PillDose(dose: DayRow) {
    val theme = LocalTheme.current
    val haptics = LocalHapticFeedback.current
    var shown by remember { mutableStateOf(false) }
    var takes by remember { mutableIntStateOf(0) }
    val drawn by animateFloatAsState(if (dose.isDone) 1f else 0f, spring(0.8f, Spring.StiffnessMediumLow), label = "check")
    val time = timeText(dose.minutes ?: 0)
    var held by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<Medicine?>(null) }
    var deleting by remember { mutableStateOf<Medicine?>(null) }
    val medicine = Store.data.medicines.firstOrNull { it.id == (dose.source as? DayRow.Source.Dose)?.id }
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Box {
            Box(Modifier.tap("Medicine at $time", holdLabel = "Edit or delete", hold = { haptics.performHapticFeedback(HapticFeedbackType.LongPress); held = true }) { shown = true }.size(64.dp, 48.dp), Alignment.Center) { Icon("pill", 46.dp, theme.listIcon, Modifier.hop(takes, 10.dp)) }
            DropdownMenu(held, { held = false }) {
                DropdownMenuItem({ T("Edit dose and times") }, { held = false; editing = medicine })
                DropdownMenuItem({ T("Delete") }, { held = false; deleting = medicine })
            }
            DropdownMenu(shown, { shown = false }) {
                Column(Modifier.padding(16.dp, 8.dp), Arrangement.spacedBy(2.dp)) {
                    T(dose.title, Type.headline)
                    if (dose.note.isNotEmpty()) T(dose.note, Type.foot)
                    T(if (dose.doneAt != null) "Taken at ${timeText(Moment.minutes(dose.doneAt))}" else "Due at $time", Type.foot, theme.secondary)
                }
            }
        }
        T(time, Type.foot, theme.secondary)
        Box(Modifier.tap(if (dose.isDone) "Taken, $time" else "Not taken yet, $time", 0.88f) {
            if (!dose.isDone) takes++
            haptics.performHapticFeedback(HapticFeedbackType.Confirm)
            Store.change { toggle(dose, Store.today) }
        }.size(64.dp, 44.dp).burst(takes, theme.taken, 30.dp, 10), Alignment.Center) {
            Box(Modifier.hop(takes, 4.dp)) {
                Check(1f, theme.notTaken, 4.2.dp, Modifier.size(20.dp, 17.dp)); Check(drawn.coerceIn(0f, 1f), theme.taken, 4.2.dp, Modifier.size(20.dp, 17.dp))
            }
        }
    }
    editing?.let { one -> Sheet({ editing = null }) { MedicineForm(one) } }
    deleting?.let { AskDelete(it) { deleting = null } }
}

@Composable
fun WaterRow() {
    val theme = LocalTheme.current
    val haptics = LocalHapticFeedback.current
    val data = Store.data
    val cups = data.cups(Store.today)
    var before by remember { mutableIntStateOf(cups) }
    var goals by remember { mutableIntStateOf(0) }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionTitle("Water", "${if (cups == 0) "0" else Water.text(cups * data.dropSize())} of ${Water.text(data.settings.waterMl.toDouble())}")
        Row {
            for (i in 0 until Water.DROPS) {
                val full = i < cups
                // Several at once fill one after the other.
                val level by animateFloatAsState(if (full) 1f else 0f, tween(380, if (full) maxOf(0, i - before) * 70 else 0), label = "drop")
                Column(
                    Modifier.weight(1f).tap("${Water.text((i + 1) * data.dropSize())}, ${if (full) "full" else "empty"}", 0.8f) {
                        before = cups
                        Store.change { tapCup(i, Store.today) }
                        if (Store.data.cups(Store.today) == Water.DROPS) goals++
                        haptics.performHapticFeedback(if (Store.data.cups(Store.today) == Water.DROPS) HapticFeedbackType.Confirm else HapticFeedbackType.ContextClick)
                    }.heightIn(min = 54.dp),
                    Arrangement.spacedBy(5.dp, Alignment.CenterVertically), Alignment.CenterHorizontally,
                ) {
                    Drop(level, theme.water, Modifier.hop(goals, 12.dp, 300 + i * 60).size(19.dp, 24.dp))
                    // Adds up from left to right, so the last full drop says how much you've had.
                    T(Water.text((i + 1) * data.dropSize()), Type.tiny, if (full) theme.ink else theme.secondary, lines = 1)
                }
            }
        }
    }
}

@Composable
private fun Drop(level: Float, color: Color, modifier: Modifier) = Canvas(modifier) {
    fun x(v: Float) = (v - 4) / 16 * size.width
    fun y(v: Float) = (v - 2) / 20 * size.height
    val shape = Path().apply {
        moveTo(x(12f), y(22f)); cubicTo(x(7.58f), y(22f), x(4f), y(18.42f), x(4f), y(14f))
        cubicTo(x(4f), y(10.5f), x(6.71f), y(7.7f), x(9.09f), y(5.13f)); lineTo(x(12f), y(2f)); lineTo(x(14.91f), y(5.13f))
        cubicTo(x(17.29f), y(7.7f), x(20f), y(10.5f), x(20f), y(14f)); cubicTo(x(20f), y(18.42f), x(16.42f), y(22f), x(12f), y(22f)); close()
    }
    clipRect(top = size.height * (1 - level)) { drawPath(shape, color) }
    drawPath(shape, color, style = Stroke(1.7.dp.toPx(), join = StrokeJoin.Round))
}

// You

@Composable
fun YouScreen() = Page {
    val theme = LocalTheme.current
    val settings = Store.data.settings
    val context = LocalContext.current
    val focus = LocalFocusManager.current
    val ask = rememberNotificationAsk()
    var erasing by remember { mutableStateOf(false) }
    var opened by remember { mutableStateOf<AppData?>(null) }
    var unreadable by remember { mutableStateOf(false) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) { opened = Store.read(context, uri); unreadable = opened == null }
    }

    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
        Box(Modifier.size(60.dp).box(theme.highlight, if (theme.isDark) theme.highlight else theme.outline, CircleShape), Alignment.Center) {
            T(settings.name.trim().take(1).uppercase().ifEmpty { "?" }, Type.title, theme.onHighlight)
        }
        Input(settings.name, { Store.settings { copy(name = it) } }, "Your name", "Your name", Type.title.copy(textAlign = TextAlign.Center), words = true) { focus.clearFocus() }
    }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        SectionTitle("Show in app")
        Toggle("Nutrition", settings.showNutrition, icon = "apple") { Store.settings { copy(showNutrition = it) } }
        Line()
        Toggle("Medicine", settings.showMedicine, icon = "pill") { Store.settings { copy(showMedicine = it) } }
        Line()
        Toggle("Water", settings.showWater, icon = "drop") { Store.settings { copy(showWater = it) } }
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { SectionTitle("Colours"); ThemePicker() }
    if (settings.showWater || settings.showNutrition) Column {
        SectionTitle("Daily goals")
        if (settings.showNutrition) {
            NumberRow("Calories", settings.calorieGoal, " ") { Store.settings { copy(calorieGoal = it) } }; Line()
            NumberRow("Protein", settings.proteinGoal, "g") { Store.settings { copy(proteinGoal = it) } }; Line()
            NumberRow("Carbs", settings.carbsGoal, "g") { Store.settings { copy(carbsGoal = it) } }; Line()
            NumberRow("Fat", settings.fatGoal, "g") { Store.settings { copy(fatGoal = it) } }
            if (settings.showWater) Line()
        }
        if (settings.showWater) Stepper("Water", Water.text(settings.waterMl.toDouble()), { Store.settings { copy(waterMl = maxOf(1000, waterMl - 200)) } }) { Store.settings { copy(waterMl = minOf(5000, waterMl + 200)) } }
    }
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        SectionTitle("Reminders")
        Toggle("Remind me to plan my day", settings.planReminder) { Store.settings { copy(planReminder = it) }; if (it) ask() }
        Note("Every morning, to add anything extra on top of your routines.")
        if (settings.planReminder) TimeRow("At", settings.planAt) { Store.settings { copy(planAt = it) } }
        // Checked again each time the clock ticks, so it goes away once they're allowed.
        val allowed = remember(Store.now) { Reminders.allowed(context) }
        if (!allowed) {
            Note("Notifications are off for Trackr, so no reminders can show.", Modifier.padding(vertical = 6.dp))
            FlatButton("Turn on notifications", Modifier.fillMaxWidth(), "bell", quiet = true, height = 44.dp) {
                context.startActivity(Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, context.packageName))
            }
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Note("Everything you add stays on this phone. Deleting the app deletes it too, so export it first if you want to keep it.")
        FlatButton("Export my data", Modifier.fillMaxWidth(), "share", quiet = true, height = 44.dp) {
            val uri = FileProvider.getUriForFile(context, "com.hanson.trackr.files", Store.backup(context))
            val send = Intent(Intent.ACTION_SEND).setType("application/json").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            context.startActivity(Intent.createChooser(send, "Trackr backup"))
        }
        FlatButton("Restore a backup", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { picker.launch(arrayOf("application/json", "application/octet-stream", "text/*")) }
        FlatButton("Erase everything", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { erasing = true }
        Note("Food data from the USDA food database and Open Food Facts (openfoodfacts.org), available under the Open Database License.")
        Note("Trackr ${BuildConfig.VERSION_NAME}")
    }
    if (erasing) Ask("Erase everything in the app?", "This can't be undone.", "Erase everything", { erasing = false }) { Store.change { AppData() } }
    opened?.let { backup -> Ask("Replace what's in the app with this backup?", "What's here now will be gone.", "Replace", { opened = null }) { Store.change { backup } } }
    if (unreadable) Ask("That file isn't a Trackr backup", "Pick a file you exported from Trackr.", "OK", { unreadable = false }) {}
}

@Composable
fun ThemePicker() {
    val theme = LocalTheme.current
    val settings = Store.data.settings
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        Choices(listOf(Shade.Phone to "Match phone", Shade.Light to "Light", Shade.Dark to "Dark"), settings.shade) { Store.settings { with(it) } }
        for (group in ThemeID.entries.chunked(3)) Row {
            for (id in group) {
                val on = settings.theme == id
                val look = Theme.of(id, theme.isDark)
                // The two colours that make the theme what it is.
                val (back, front) = when {
                    id == ThemeID.Gray -> if (look.isDark) Color(0xFF6E6E75) to Color.White else Color(0xFFC2C2C9) to Color(0xFF6E6E75)
                    look.flat -> look.notTaken to look.action
                    look.hero != look.card -> look.hero to look.action
                    id == ThemeID.Lemon && !look.isDark -> look.action to look.card
                    else -> look.background to look.action
                }
                val line = if (look.flat) Color.Transparent else theme.ink
                Column(Modifier.weight(1f).semantics { selected = on }.tap { Store.settings { copy(theme = id) } }, Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                    Box(Modifier.size(44.dp)) {
                        Box(Modifier.size(29.dp).background(back, CircleShape).border(outlineWidth, line, CircleShape))
                        Box(Modifier.offset(15.dp, 15.dp).size(29.dp).background(front, CircleShape).border(outlineWidth, line, CircleShape))
                    }
                    T(id.name, if (on) Type.subMedium else Type.foot, if (on) theme.ink else theme.secondary)
                }
            }
        }
    }
}

// The first time

@Composable
fun WelcomeScreen() {
    val settings = Store.data.settings
    val focus = LocalFocusManager.current
    val ask = rememberNotificationAsk()
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).safeDrawingPadding().padding(20.dp, 28.dp, 20.dp, 24.dp), Arrangement.spacedBy(26.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            T("Welcome to Trackr.", Type.big)
            T("Your tasks, routines, food, medicine and water in one place. Everything stays on this phone.", Type.body, LocalTheme.current.secondary)
        }
        Field("Your name (optional)", "Sam", settings.name) { Store.settings { copy(name = it) } }
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { SectionTitle("Pick your colours"); ThemePicker() }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            SectionTitle("What do you want to track?")
            Toggle("Food and calories", settings.showNutrition, icon = "apple") { Store.settings { copy(showNutrition = it) } }
            Line()
            Toggle("Medicine", settings.showMedicine, icon = "pill") { Store.settings { copy(showMedicine = it) } }
            Line()
            Toggle("Water", settings.showWater, icon = "drop") { Store.settings { copy(showWater = it) } }
        }
        Column {
            Toggle("Remind me to plan my day", settings.planReminder) { Store.settings { copy(planReminder = it) } }
            if (settings.planReminder) TimeRow("Every morning at", settings.planAt) { Store.settings { copy(planAt = it) } }
        }
        FlatButton("Start", Modifier.fillMaxWidth()) {
            focus.clearFocus()
            Store.settings { copy(name = name.trim(), welcomed = true) }
            if (settings.planReminder) ask()
        }
        Note("You can change all of this later on the You tab.", Modifier.align(Alignment.CenterHorizontally))
    }
}
