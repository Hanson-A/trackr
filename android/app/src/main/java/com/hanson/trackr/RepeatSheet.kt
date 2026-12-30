package com.hanson.trackr

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import java.time.format.DateTimeFormatter
import java.util.Locale

private fun shortDay(key: String) = Day.date(key)?.format(DateTimeFormatter.ofPattern("EEE, MMM d", Locale.US)) ?: key
private fun weeks(n: Int) = if (n == 1) "1 week" else "$n weeks"
private val weekdayNames = listOf("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")

/** Plans that repeat for weeks, and a way to start one from the chosen day. */
@Composable
fun Repeats(day: String, open: (FoodPlan) -> Unit) = Column {
    val theme = LocalTheme.current
    val own = Store.data.planned(day).filter { it.planID == null }
    for (plan in Store.data.foodPlans.filter { it.end >= Store.today }) {
        Row(Modifier.fillMaxWidth().heightIn(min = 50.dp).tap(scale = 0.98f) { open(plan) }, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Icon("repeat", 22.dp, theme.listIcon)
            Column(Modifier.weight(1f)) {
                T(if (plan.second == null) "Repeating week" else "Two weeks taking turns", Type.headline)
                T("Until ${shortDay(plan.end)}", Type.foot, theme.secondary)
            }
            Icon("right", 18.dp, theme.secondary)
        }
        Line()
    }
    FlatButton(if (own.isEmpty()) "Plan for several weeks" else "Repeat this plan", Modifier.fillMaxWidth().padding(top = 8.dp), "repeat", quiet = true, height = 44.dp) {
        open(FoodPlan(start = day, first = own.map { FoodPlan.Item(entry = it) }))
    }
}

/** Repeats a week of food for a number of weeks, or two weeks that take turns. */
@Composable
fun RepeatSheet(start: FoodPlan) {
    val theme = LocalTheme.current
    val today = Store.today
    var plan by remember { mutableStateOf(start) }
    var onSecond by remember { mutableStateOf(false) }
    // Null is every day.
    var weekday by remember { mutableStateOf<Int?>(null) }
    var adding by remember { mutableStateOf<Meal?>(null) }
    val saved = Store.data.foodPlans.firstOrNull { it.id == start.id }
    val started = saved != null && saved.start <= today
    // Foods already planned on the first day, which the plan takes over.
    val seeds = remember { if (saved != null) emptySet() else Store.data.planned(start.start).filter { it.planID == null }.map { it.id }.toSet() }
    val week = if (onSecond) plan.second.orEmpty() else plan.first
    fun change(edit: (List<FoodPlan.Item>) -> List<FoodPlan.Item>) { plan = if (onSecond) plan.copy(second = edit(plan.second.orEmpty())) else plan.copy(first = edit(plan.first)) }

    SheetFrame(if (saved != null) "Edit plan" else "Repeat a plan", if (saved != null) "Save plan" else "Plan ${weeks(plan.weeks)}",
        canSave = plan.first.isNotEmpty() && plan.second?.isEmpty() != true,
        save = { val new = plan; Store.change { copy(plannedFoods = plannedFoods.filterNot { it.id in seeds && it.day in new.start..new.end }).save(new, today) } },
        delete = if (saved != null) ({ Store.change { deletePlan(start.id, today) } }) else null,
        deleteNote = "Food from this plan you haven't eaten goes too, from today on.") {
        Column {
            Stepper("Repeat for", weeks(plan.weeks), { plan = plan.copy(weeks = maxOf(1, plan.weeks - 1)) }) { plan = plan.copy(weeks = minOf(FoodPlan.LONGEST, plan.weeks + 1)) }; Line()
            if (started) Row(Modifier.fillMaxWidth().heightIn(min = 46.dp), verticalAlignment = Alignment.CenterVertically) {
                T("Started", Type.headline, modifier = Modifier.weight(1f)); T(shortDay(plan.start), Type.headline)
            } else DateRow("Starting", plan.start) { if (it >= today) plan = plan.copy(start = it) }
            Line()
            Toggle("Take turns with a second week", plan.second != null) { on -> plan = plan.copy(second = if (on) emptyList() else null); onSecond = on; weekday = null }
        }
        if (plan.second != null) Choices(listOf(false to "Week 1", true to "Week 2"), onSecond) { onSecond = it }
        Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp)) {
            for (day in listOf(null) + (1..7)) {
                val on = day == weekday
                val color = if (on) theme.onHighlight else theme.ink
                val name = if (day == null) "Every day" else weekdayNames[day - 1]
                Row(Modifier.semantics { selected = on }.tap(name) { weekday = day }
                    .box(if (on) theme.highlight else theme.surface, if (on && theme.isDark) theme.highlight else theme.outline, CircleShape)
                    .heightIn(min = 36.dp).padding(horizontal = 14.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                    T(name, Type.subMedium, color, lines = 1)
                    if (week.any { it.weekday == day }) Box(Modifier.size(5.dp).background(color, CircleShape))
                }
            }
        }
        for (meal in Meal.entries) Column {
            // One weekday also shows what every day has, since both end up on it.
            val items = week.filter { it.entry.slot == meal && (it.weekday == weekday || it.weekday == null) }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                T(meal.name, Type.section, modifier = Modifier.weight(1f))
                if (items.isNotEmpty()) T("${big(items.sumOf { it.entry.calories })} Cals", Type.sub, theme.secondary)
                IconButton("plus", "Add to ${meal.name}", 22.dp) { adding = meal }
            }
            for (item in items) key(item.id) {
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                    Icon(item.entry.icon, 24.dp, theme.listIcon)
                    Column(Modifier.weight(1f)) {
                        T(item.entry.name, Type.headline, lines = 1)
                        T(listOfNotNull(if (weekday != null && item.weekday == null) "Every day" else null, item.entry.detail, "${item.entry.calories} Cals").joinToString(), Type.foot, theme.secondary, lines = 1)
                    }
                    IconButton("close", "Remove ${item.entry.name}", 16.dp) { change { list -> list.filter { it.id != item.id } } }
                }
                if (item.id != items.last().id) Line()
            }
            if (items.isEmpty()) Line()
        }
        val runs = if (plan.second == null) "Runs until ${shortDay(plan.end)}."
            else "Week 1 starts ${shortDay(plan.start)}, week 2 ${shortDay(Day.add(7, plan.start))}, and they take turns until ${shortDay(plan.end)}."
        Note((if (plan.second?.isEmpty() == true) "Add food to week 2 to save. " else "") + runs +
            if (started) " Saving starts from tomorrow and resets the days ahead." else " You can still change any single day on Nutrition without changing the plan.")
    }
    adding?.let { meal ->
        Sheet({ adding = null }) {
            FoodPicker(plan.start, meal, "Add to ${meal.name.lowercase()}", several = true) { new ->
                val item = FoodPlan.Item(weekday = weekday, entry = new.copy(meal = meal)); change { it + item }
            }
        }
    }
}
