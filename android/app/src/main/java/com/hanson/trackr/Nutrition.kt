package com.hanson.trackr

import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

/** What's open on top of the Nutrition tab. */
private sealed interface Open {
    data class Edit(val entry: FoodEntry) : Open
    data class Pick(val meal: Meal) : Open
    data class Swap(val entry: FoodEntry) : Open
    data class Keep(val meal: SavedMeal) : Open
    data object Goals : Open
    data class Icon(val choice: IconChoice) : Open
}

@Composable
fun NutritionScreen() {
    val data = Store.data
    val today = Store.today
    val day = Store.foodDay ?: today
    val ahead = day > today
    var open by remember { mutableStateOf<Open?>(null) }
    DisposableEffect(Unit) { onDispose { Store.foodDay = null } }

    Page {
        DayTitle(day, today)
        Ring(day, ahead) { open = Open.Edit(it) }
        Macros(if (ahead) data.planned(day).total() else data.foods(day).total())
        Bottles(day)
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) { for (meal in Meal.entries) MealPart(meal, day, today) { open = it } }
        FlatButton("Goals", Modifier.fillMaxWidth(), "calculator", quiet = true, height = 44.dp) { open = Open.Goals }
    }
    val close = { open = null }
    when (val now = open) {
        null -> {}
        is Open.Edit -> Sheet(close) { EntrySheet(now.entry) }
        is Open.Pick -> Sheet(close) { FoodPicker(day, now.meal) }
        is Open.Swap -> Sheet(close) { FoodPicker(day, now.entry.slot, "Instead of ${now.entry.name}", onAdd = { new -> Store.change { swap(now.entry, new, today) } }) }
        is Open.Keep -> Sheet(close) { MealForm(saved = now.meal) }
        Open.Goals -> Sheet(close) { GoalsGlance() }
        is Open.Icon -> Sheet(close) { IconPicker(now.choice) }
    }
}

@Composable
private fun DayTitle(day: String, today: String) {
    var picking by remember { mutableStateOf(false) }
    fun go(to: String) { Store.foodDay = if (to == today) null else to }
    Row(verticalAlignment = Alignment.CenterVertically) {
        IconButton("left", "Day before", 20.dp) { go(Day.add(-1, day)) }
        PageTitle("Nutrition", Day.name(day, today) + if (day > today) " (plan)" else "", Modifier.weight(1f).tap(scale = 0.97f) { picking = true })
        IconButton("right", "Day after", 20.dp) { go(Day.add(1, day)) }
    }
    if (picking) {
        val state = rememberDatePickerState((Day.date(day) ?: LocalDate.now()).atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli())
        DatePickerDialog({ picking = false }, {
            Box(Modifier.padding(12.dp)) {
                FlatButton("Go", Modifier.width(110.dp)) {
                    state.selectedDateMillis?.let { go(Day.key(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate())) }
                    picking = false
                }
            }
        }) { DatePicker(state) }
    }
}

// Calories

/** Where logged food sits around the ring, in degrees clockwise from the right. */
private val spots = listOf(-130, -50, 174, 30, 133, -9, -90, 78)

/** A slow, wobbly hover. Each one drifts differently so nothing moves in step. */
private fun Modifier.floating(seed: Int): Modifier = composed {
    val t by rememberInfiniteTransition(label = "float").animateFloat(0f, (2 * PI).toFloat(), infiniteRepeatable(tween(4200 + seed * 350, easing = LinearEasing)), label = "float")
    graphicsLayer { rotationZ = 7 * sin(t + seed * 2.1f); translationY = 4.dp.toPx() * sin(t + seed * 1.1f); translationX = 2.5.dp.toPx() * cos(t + seed * 1.7f) }
}

@Composable
private fun Ring(day: String, ahead: Boolean, edit: (FoodEntry) -> Unit) {
    val theme = LocalTheme.current
    val data = Store.data
    var showLeft by remember { mutableStateOf(false) }
    val planned = data.planned(day).total().kcal.roundToInt()
    val eaten = if (ahead) planned else data.foods(day).total().kcal.roundToInt()
    val goal = maxOf(1, data.settings.calorieGoal)
    val share by animateFloatAsState(minOf(1f, eaten / goal.toFloat()), spring(0.75f, Spring.StiffnessLow), label = "ring")
    val shown by animateIntAsState(if (showLeft) abs(goal - eaten) else eaten, tween(450), label = "cals")
    Box(Modifier.fillMaxWidth().padding(vertical = 40.dp), Alignment.Center) {
        Canvas(Modifier.size(172.dp)) {
            fun arc(color: Color, width: Float, sweep: Float) {
                val inset = 7.6.dp.toPx()
                drawArc(color, -90f, sweep, false, Offset(inset, inset), Size(size.width - 2 * inset, size.height - 2 * inset),
                    style = Stroke(width.dp.toPx(), cap = StrokeCap.Round))
            }
            arc(theme.outline, 15.2f, 360f); arc(theme.surface, 12.4f, 360f)
            if (share > 0.001f) { arc(theme.actionOutline, 15.2f, 360 * share); arc(theme.action, 12.4f, 360 * share) }
        }
        Column(Modifier.size(126.dp, 100.dp).tap("${big(eaten)} of ${big(goal)} calories", 0.97f) { showLeft = !showLeft },
            Arrangement.Center, Alignment.CenterHorizontally) {
            T(big(shown), Type.big)
            T(if (showLeft) (if (eaten > goal) "Cals over" else "Cals left") else "of ${big(goal)} Cals", Type.sub, theme.secondary)
            if (planned > 0) T(if (ahead) "planned" else "${big(planned)} planned", Type.foot, theme.secondary)
        }
        (if (ahead) data.planned(day) else data.foods(day)).takeLast(spots.size).forEachIndexed { i, entry ->
            key(entry.id) {
                val angle = spots[i] * PI / 180
                val size = remember { Animatable(0.2f) }
                LaunchedEffect(Unit) { size.animateTo(1f, spring(0.5f, Spring.StiffnessLow)) }
                Box(Modifier.offset((cos(angle) * 113).dp, (sin(angle) * 113).dp).tap("${entry.name}, ${entry.calories} calories") { edit(entry) }
                    .size(44.dp).graphicsLayer { scaleX = size.value; scaleY = size.value }, Alignment.Center) {
                    Icon(entry.icon, 42.dp, theme.ink, Modifier.floating(i))
                }
            }
        }
    }
}

@Composable
private fun Macros(n: Nutrients) {
    val theme = LocalTheme.current
    val settings = Store.data.settings
    Row(horizontalArrangement = Arrangement.spacedBy(20.dp)) {
        for ((i, one) in listOf(Triple("Protein", n.protein, settings.proteinGoal), Triple("Carbs", n.carbs, settings.carbsGoal), Triple("Fat", n.fat, settings.fatGoal)).withIndex()) {
            val (name, value, goal) = one
            val share by animateFloatAsState((value / maxOf(1, goal)).toFloat().coerceIn(0f, 1f), spring(0.8f, Spring.StiffnessLow), label = name)
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { contentDescription = "$name, ${value.roundToInt()} of $goal grams" }, Arrangement.spacedBy(6.dp)) {
                Row(verticalAlignment = Alignment.Bottom) {
                    T(name, Type.foot, theme.secondary, Modifier.weight(1f), lines = 1); T("${value.roundToInt()} g", Type.subMedium, lines = 1)
                }
                Box(Modifier.fillMaxWidth().height(9.dp).box(theme.surface, theme.outline, CircleShape)) {
                    if (share > 0.01f) Box(Modifier.fillMaxHeight().fillMaxWidth(share).background(theme.macros[i], CircleShape))
                }
            }
        }
    }
}

// Diary

@Composable
private fun MealPart(meal: Meal, day: String, today: String, open: (Open) -> Unit) {
    val theme = LocalTheme.current
    val data = Store.data
    val ahead = day > today
    val entries = data.foods(day).filter { it.slot == meal }
    val planned = data.planned(day).filter { it.slot == meal }
    val last = Day.add(-1, day)
    // Before a day that hasn't come yet, the day before may only have a plan itself.
    val before = (data.foods(last) + if (last >= today) data.planned(last) else emptyList()).filter { it.slot == meal }
    Column {
        Row(verticalAlignment = Alignment.CenterVertically) {
            T(meal.name, Type.section, modifier = Modifier.weight(1f).semantics { heading() })
            val counted = if (ahead) planned else entries
            if (counted.isNotEmpty()) T("${big(counted.sumOf { it.calories })} Cals", Type.sub, theme.secondary)
            if (entries.isNotEmpty() || before.isNotEmpty() || (planned.size > 1 && !ahead)) Options("Options for ${meal.name}", "more") { item ->
                if (planned.size > 1 && !ahead) item("Ate everything planned") { Store.change { eat(planned.map { it.id }.toSet()) } }
                if (before.isNotEmpty()) item("Copy from the day before") { Store.change { copyFood(before, day, today) } }
                if (entries.isNotEmpty()) {
                    if (day != today) item("Copy to today") { Store.change { copyFood(entries, today, today) } }
                    if (entries.size > 1) item("Combine into one meal") { Store.change { combine(entries, meal, day) } }
                    item("Save as a meal") { open(Open.Keep(SavedMeal(items = entries.flatMap { it.items ?: listOf(it) }))) }
                }
            }
            IconButton("plus", "Add to ${meal.name}", 22.dp) { open(Open.Pick(meal)) }
        }
        planned.forEachIndexed { i, entry -> key(entry.id) {
            PlannedRow(entry, ahead, open)
            if (i < planned.size - 1 || entries.isNotEmpty()) Line()
        } }
        entries.forEachIndexed { i, entry -> key(entry.id) {
            Row(Modifier.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                FoodLine(entry.icon, entry.name, entry.detail, Modifier.weight(1f)) { open(Open.Edit(entry)) }
                T("${entry.calories}", Type.headline)
                Options("Options for ${entry.name}", "dots") { item ->
                    if (day != today) item("Copy to today") { Store.change { copyFood(listOf(entry), today, today) } }
                    if (entry.items != null) item("Split into separate foods") { Store.change { split(entry.id) } }
                    entry.food?.let { food -> item(if (data.isSaved(food)) "Remove from saved" else "Save this food") { Store.change { toggleSaved(food) } } }
                    item("Change the icon") { open(Open.Icon(IconChoice(entry.iconKey, entry.name, entry.icon))) }
                    item("Delete") { Store.change { removeFood(entry.id) } }
                }
                if (entry.fromPlan == true) Box(Modifier.offset(x = 10.dp)) { Tick(true, "Ate ${entry.name}") { Store.change { uneat(entry.id) } } }
            }
            if (i < entries.size - 1) Line()
        } }
        if (entries.isEmpty() && planned.isEmpty()) Line()
    }
}

/** Food you planned. It's quieter than eaten food, and only counts once it's ticked. */
@Composable
private fun PlannedRow(entry: FoodEntry, ahead: Boolean, open: (Open) -> Unit) {
    val theme = LocalTheme.current
    Row(Modifier.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        FoodLine(entry.icon, entry.name, listOfNotNull(if (ahead) null else "Planned", entry.detail, "${entry.calories} Cals").joinToString(), Modifier.weight(1f),
            if (ahead) theme.ink else theme.secondary) { open(Open.Edit(entry)) }
        Options("Options for ${entry.name}", "dots") { item ->
            item("Replace") { open(Open.Swap(entry)) }
            item("Change the amount") { open(Open.Edit(entry)) }
            item("Change the icon") { open(Open.Icon(IconChoice(entry.iconKey, entry.name, entry.icon))) }
            if (entry.items != null) item("Split into separate foods") { Store.change { split(entry.id) } }
            item("Remove") { Store.change { removeFood(entry.id) } }
        }
        if (!ahead) Box(Modifier.offset(x = 10.dp)) { Tick(false, "Not eaten yet, ${entry.name}") { Store.change { eat(setOf(entry.id)) } } }
    }
}

/** An icon, a name and one line about it. */
@Composable
fun FoodLine(icon: String, name: String, detail: String?, modifier: Modifier = Modifier, color: Color = LocalTheme.current.ink, open: () -> Unit) =
    Row(modifier.heightIn(min = 48.dp).tap(scale = 0.98f, action = open), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Icon(icon, 25.dp, LocalTheme.current.listIcon)
        Column(Modifier.weight(1f).padding(vertical = 4.dp), Arrangement.spacedBy(1.dp)) {
            T(name, Type.headline, color, lines = 2)
            if (!detail.isNullOrEmpty()) T(detail, Type.foot, LocalTheme.current.secondary, lines = 1)
        }
    }

@Composable
fun Options(label: String, icon: String, items: @Composable (item: @Composable (String, () -> Unit) -> Unit) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        IconButton(icon, label, 20.dp) { open = true }
        DropdownMenu(open, { open = false }) { items { text, action -> DropdownMenuItem({ T(text) }, { open = false; action() }) } }
    }
}
