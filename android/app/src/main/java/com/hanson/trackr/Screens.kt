package com.hanson.trackr

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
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

// Medicine and water without food

@Composable
fun HealthScreen() = Page {
    PageTitle("Health", Day.name(Store.today, Store.today))
    Bottles(Store.today)
}

// Colours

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
