package com.hanson.trackr

import android.content.Context
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.roundToInt

private val loading = Mutex()

/** Reads the food list the first time it's needed. */
suspend fun loadFoods(context: Context) = withContext(Dispatchers.Default) {
    loading.withLock {
        fun text(name: String) = context.assets.open(name).use { it.readBytes().decodeToString() }
        if (FastFood.chains.isEmpty()) FastFood.load(text("fastfood.json"))
        if (FoodList.rows.isEmpty()) FoodList.load(text("foods.json"))
    }
}

// Small pieces

/** A number you type. Tapping it clears it, and leaving it empty puts the old number back. */
@Composable
fun NumberInput(value: Double, label: String, change: (Double) -> Unit, modifier: Modifier = Modifier, style: TextStyle = Type.headline.copy(textAlign = TextAlign.Center),
                show: (Double) -> String = { num(it) }, decimals: Boolean = true) {
    val theme = LocalTheme.current
    val focus = LocalFocusManager.current
    var typing by remember { mutableStateOf<String?>(null) }
    BasicTextField(
        typing ?: show(value),
        { new ->
            val text = new.replace(',', '.').filter { it.isDigit() || (decimals && it == '.') }.take(7)
            typing = text
            text.toDoubleOrNull()?.let(change)
        },
        modifier.semantics { contentDescription = label }.onFocusChanged { typing = if (it.isFocused) typing ?: "" else null },
        singleLine = true, textStyle = style.copy(color = theme.ink), cursorBrush = SolidColor(theme.accentText),
        keyboardOptions = KeyboardOptions(keyboardType = if (decimals) KeyboardType.Decimal else KeyboardType.Number, imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions { focus.clearFocus() },
    ) { field ->
        Box(contentAlignment = Alignment.Center) {
            if (typing == "") T(show(value), style, theme.secondary.copy(alpha = 0.6f), lines = 1)
            field()
        }
    }
}

@Composable
fun NumberRow(title: String, value: Int, unit: String = "", change: (Int) -> Unit) {
    val theme = LocalTheme.current
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        T(title, Type.headline, modifier = Modifier.weight(1f))
        Box(Modifier.width(92.dp).box(theme.surface, theme.outline, RoundedCornerShape(12.dp)).padding(8.dp, 7.dp), Alignment.Center) {
            NumberInput(value.toDouble(), title, { change(it.roundToInt()) }, Modifier.fillMaxWidth(), decimals = false)
        }
        if (unit.isNotEmpty()) T(unit, Type.body, theme.secondary, Modifier.width(22.dp))
    }
}

@Composable
private fun SearchBox(prompt: String, text: String, change: (String) -> Unit, submit: () -> Unit = {}) {
    val theme = LocalTheme.current
    Row(Modifier.fillMaxWidth().box(theme.surface, theme.outline, CircleShape).height(46.dp).padding(start = 18.dp, end = if (text.isEmpty()) 18.dp else 4.dp),
        Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Icon("search", 22.dp)
        Input(text, change, prompt, prompt, Type.body, Modifier.weight(1f), ImeAction.Search, onAction = submit)
        if (text.isNotEmpty()) IconButton("close", "Clear search", 16.dp) { change("") }
    }
}

@Composable
private fun AddButton(label: String, action: () -> Unit) {
    val theme = LocalTheme.current
    Box(Modifier.size(44.dp).tap(label, 0.88f, action = action), Alignment.Center) {
        Box(Modifier.size(34.dp).box(theme.action, theme.actionOutline, CircleShape), Alignment.Center) { Icon("plus", 18.dp, theme.onAction) }
    }
}

@Composable
private fun SheetTop(title: String, trailing: @Composable () -> Unit = { Spacer(Modifier.size(44.dp)) }) {
    val close = LocalClose.current
    Row(Modifier.fillMaxWidth().padding(14.dp, 14.dp, 14.dp, 0.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton("close", "Close", 20.dp, action = close)
        Box(Modifier.weight(1f), Alignment.Center) { T(title, Type.headline, lines = 1) }
        trailing()
    }
}

@Composable
fun MealChoices(meal: Meal, change: (Meal) -> Unit) = Choices(Meal.entries.map { it to it.name }, meal, change)

@Composable
private fun BoxScope.DoneBar(count: Int, word: String) {
    val close = LocalClose.current
    AnimatedVisibility(count > 0, Modifier.align(Alignment.BottomCenter), slideInVertically { it } + fadeIn(), slideOutVertically { it } + fadeOut()) {
        Box(Modifier.navigationBarsPadding().padding(20.dp)) { FlatButton("Done, $count $word", Modifier.fillMaxWidth(), action = close) }
    }
}

// Finding food

private enum class Side { Recent, Saved, Meals, FastFood }
private sealed interface Tool {
    data object Scan : Tool
    data object Quick : Tool
    data object Build : Tool
    data class Recipe(val meal: SavedMeal) : Tool
    data class Portion(val food: FoodItem) : Tool
    data class Menu(val chain: FastFood.Chain) : Tool
    data class Edit(val entry: FoodEntry) : Tool
}

/** Finds a food and logs it, or plans it for another day. With [onAdd] the food goes there instead. */
@Composable
fun FoodPicker(day: String, start: Meal, title: String = "", several: Boolean = false, onAdd: ((FoodEntry) -> Unit)? = null) {
    val theme = LocalTheme.current
    val close = LocalClose.current
    val context = LocalContext.current
    val haptics = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val today = Store.today
    val data = Store.data

    var meal by remember { mutableStateOf(start) }
    // The Plan side: the same foods, but for a day you pick, and not counted until you tick them.
    var planning by remember { mutableStateOf(onAdd == null && day > today) }
    var planDay by remember { mutableStateOf(if (day > today) day else Day.add(1, today)) }
    var showPlan by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var found by remember { mutableStateOf(emptyList<FoodItem>()) }
    var dishes by remember { mutableStateOf(emptyList<FastFood.Dish>()) }
    var allDishes by remember { mutableStateOf(false) }
    var online by remember { mutableStateOf(emptyList<FoodItem>()) }
    var searching by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf<String?>(null) }
    var side by remember { mutableStateOf(Side.Recent) }
    var tool by remember { mutableStateOf<Tool?>(null) }
    var added by remember { mutableIntStateOf(0) }
    var ready by remember { mutableStateOf(FoodList.rows.isNotEmpty()) }
    val target = if (planning) planDay else minOf(day, today)

    fun add(new: FoodEntry) {
        val entry = Store.data.opened(new)
        haptics.performHapticFeedback(HapticFeedbackType.Confirm)
        if (onAdd != null) { onAdd(entry); if (several) added++ else close() }
        else { Store.change { if (planning) plan(entry) else log(entry, today) }; added++ }
    }
    fun quick(food: FoodItem) = add(FoodEntry.of(food, meal = meal, day = target))
    fun again(entry: FoodEntry) = add(entry.copy(id = newId(), day = target, meal = meal, fromPlan = null))
    fun searchOnline() {
        val text = query.trim()
        if (text.isEmpty() || searching) return
        searching = true
        scope.launch {
            val list = withContext(Dispatchers.IO) { runCatching { OpenFoodFacts.search(text) }.getOrNull() }
            searching = false
            if (text != query.trim()) return@launch
            online = list.orEmpty()
            note = if (list == null) "Couldn't reach Open Food Facts. Check your connection and try again." else if (list.isEmpty()) "Nothing found for \"$text\"." else null
        }
    }

    LaunchedEffect(Unit) { loadFoods(context); ready = true }
    LaunchedEffect(query, ready) {
        online = emptyList(); note = null
        delay(120)
        val text = query
        val (list, menus) = withContext(Dispatchers.Default) {
            val menus = FastFood.search(text, limit = 60)
            // Only guess when nothing has all the words, or "big mac" finds mackerel.
            (if (menus.isEmpty()) FoodList.searchLoosely(text) else FoodList.search(text)) to menus
        }
        found = list; dishes = menus; allDishes = false
    }

    Box(Modifier.fillMaxSize()) {
        Column {
            if (onAdd != null) SheetTop(title) else Row(Modifier.fillMaxWidth().padding(14.dp, 14.dp, 14.dp, 0.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton("close", "Close", 20.dp, action = close)
                Row(Modifier.weight(1f), Arrangement.spacedBy(24.dp, Alignment.CenterHorizontally)) {
                    SideTitle("Log food", !planning) { planning = false; added = 0 }
                    SideTitle("Plan", planning) { planning = true; added = 0 }
                }
                Spacer(Modifier.size(44.dp))
            }
            LazyColumn(Modifier.fillMaxSize().imePadding(), contentPadding = PaddingValues(20.dp, 16.dp, 20.dp, 110.dp)) {
                item("top") {
                    Column(Modifier.padding(bottom = 20.dp), Arrangement.spacedBy(18.dp)) {
                        if (planning) DayRowPicker(planDay, today) { planDay = it; added = 0 }
                        if (onAdd == null) MealChoices(meal) { meal = it }
                        if (planning) PlanSoFar(planDay, showPlan, { showPlan = !showPlan }) { tool = Tool.Edit(it) }
                        SearchBox("Search foods", query, { query = it }) { searchOnline() }
                    }
                }
                if (query.isBlank()) {
                    item("tools") {
                        Column(Modifier.padding(bottom = 14.dp), Arrangement.spacedBy(18.dp)) {
                            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                ToolButton("barcode", "Scan", Modifier.weight(1f)) { tool = Tool.Scan }
                                ToolButton("edit", "Quick add", Modifier.weight(1f)) { tool = Tool.Quick }
                                if (onAdd == null) ToolButton("bowl", "Build meal", Modifier.weight(1f)) { tool = Tool.Build }
                            }
                            Choices(listOf(Side.Recent to "Recent", Side.Saved to "Saved", Side.Meals to "Meals", Side.FastFood to "Fast food"), side) { side = it }
                        }
                    }
                    when (side) {
                        Side.Recent -> {
                            val recent = data.recentFoods()
                            if (recent.isEmpty()) empty("Foods you log show up here, so the next time is one tap.")
                            rows(recent, { it.id }) { entry ->
                                Found(entry.kind, entry.name, listOfNotNull(entry.food?.brand, entry.amountText, "${entry.calories} Cals"),
                                    { val food = entry.food; if (food != null) tool = Tool.Portion(food) else again(entry) }) { again(entry) }
                            }
                        }
                        Side.Saved -> {
                            if (data.savedFoods.isEmpty()) empty("Tap the star on a food to keep it here.")
                            rows(data.savedFoods, { it.id }) { food -> Found(food, { tool = Tool.Portion(food) }) { quick(food) } }
                        }
                        Side.Meals -> {
                            item("new") { FlatButton("New meal or recipe", Modifier.fillMaxWidth(), "plus", quiet = true, height = 44.dp) { tool = Tool.Recipe(SavedMeal()) } }
                            if (data.savedMeals.isEmpty()) empty("Group foods you eat together, or build a recipe and log it by the serving.")
                            rows(data.savedMeals, { it.id }) { saved ->
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    FoodLine(FoodKind.Meal, saved.name, "${if (saved.items.size == 1) "1 food" else "${saved.items.size} foods"}, ${saved.perServing.kcal.roundToInt()} Cals a serving",
                                        Modifier.weight(1f)) { tool = Tool.Portion(saved.food) }
                                    IconButton("edit", "Edit ${saved.name}", 20.dp, theme.secondary) { tool = Tool.Recipe(saved) }
                                    AddButton("Add ${saved.name}") { quick(saved.food) }
                                }
                            }
                        }
                        Side.FastFood -> rows(FastFood.chains, { it.id }) { chain ->
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                FoodLine(FoodKind.FastFood, chain.name, "${chain.dishes.size} items", Modifier.weight(1f)) { tool = Tool.Menu(chain) }
                                Icon("right", 18.dp, theme.secondary)
                            }
                        }
                    }
                } else {
                    val wanted = FoodList.words(query)
                    val own = (data.savedMeals.map { it.food } + data.savedFoods).filter { FoodList.score(wanted, FoodList.words(it.name + " " + it.brand.orEmpty()), true) != null }
                    // Plain foods like "egg" list first. "Big Mac" lists the menus first.
                    val dishesLast = found.firstOrNull()?.isCommon == true && !FastFood.names(wanted)
                    fun menus() {
                        if (dishes.isEmpty()) return
                        section("Fast food")
                        rows(if (allDishes) dishes else dishes.take(4), { "dish-${it.id}" }) { dish -> DishRow(dish, true, { tool = Tool.Portion(dish.usual) }) { quick(it) } }
                        if (dishes.size > 4 && !allDishes) item("more-dishes") { FlatButton("Show ${dishes.size - 4} more", Modifier.fillMaxWidth().padding(top = 8.dp), quiet = true, height = 44.dp) { allDishes = true } }
                    }
                    if (own.isNotEmpty()) { section("Yours"); rows(own, { "own-${it.id}" }) { food -> Found(food, { tool = Tool.Portion(food) }) { quick(food) } } }
                    if (!dishesLast) menus()
                    if (found.isNotEmpty()) { section("Foods"); rows(found, { it.id }) { food -> Found(food, { tool = Tool.Portion(food) }) { quick(food) } } }
                    if (dishesLast) menus()
                    section("Brands", "Open Food Facts")
                    if (online.isEmpty()) item("online") {
                        Column(Modifier.padding(top = 4.dp), Arrangement.spacedBy(8.dp)) {
                            note?.let { T(it, color = theme.secondary) }
                            if (searching) Box(Modifier.fillMaxWidth().height(50.dp), Alignment.Center) { CircularProgressIndicator(Modifier.size(26.dp), strokeWidth = 3.dp) }
                            else FlatButton("Search brands online", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { searchOnline() }
                        }
                    }
                    rows(online, { "online-${it.id}" }) { food -> Found(food, { tool = Tool.Portion(food) }) { quick(food) } }
                    item("hand") { FlatButton("Add it by hand", Modifier.fillMaxWidth().padding(top = 16.dp), quiet = true, height = 44.dp) { tool = Tool.Quick } }
                }
            }
        }
        DoneBar(added, if (planning) "planned" else "added")
    }

    val done = { tool = null }
    when (val now = tool) {
        null -> {}
        Tool.Scan -> Sheet(done) { BarcodeSheet(meal, target, ::add) }
        Tool.Quick -> Sheet(done) { QuickForm(remember { FoodEntry(day = target, meal = meal) }, ::add) }
        Tool.Build -> Sheet(done) { MealForm(remember { FoodEntry(day = target, meal = meal, items = emptyList()) }, onSave = ::add) }
        is Tool.Recipe -> Sheet(done) { MealForm(saved = now.meal) }
        is Tool.Portion -> Sheet(done) { PortionSheet(now.food, meal, target, onSave = ::add) }
        is Tool.Menu -> Sheet(done) { MenuSheet(now.chain, meal, target, onAdd != null && !several, ::add) }
        is Tool.Edit -> Sheet(done) { EntrySheet(now.entry) }
    }
}

@Composable
private fun SideTitle(name: String, on: Boolean, pick: () -> Unit) {
    val theme = LocalTheme.current
    val width by animateFloatAsState(if (on) 1f else 0f, label = "side")
    Column(Modifier.width(IntrinsicSize.Max).semantics { selected = on }.tap(role = androidx.compose.ui.semantics.Role.Tab) { if (!on) pick() }.height(44.dp),
        Arrangement.spacedBy(4.dp, Alignment.CenterVertically)) {
        T(name, Type.headline, if (on) theme.ink else theme.secondary)
        Box(Modifier.fillMaxWidth().height(2.5.dp).graphicsLayer { scaleX = width; alpha = width }.background(theme.ink, CircleShape))
    }
}

/** Two weeks to pick from, starting today. */
@Composable
private fun DayRowPicker(day: String, today: String, pick: (String) -> Unit) {
    val theme = LocalTheme.current
    val keys = (0L until 14L).map { Day.add(it, today) }.let { if (day in it) it else it + day }
    Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp)) {
        for (key in keys) {
            val on = key == day
            val color = if (on) theme.onHighlight else theme.ink
            val name = Day.name(key, today)
            val short = if (name == "Today" || name == "Tomorrow") name else Day.date(key)?.format(DateTimeFormatter.ofPattern("EEE d", Locale.US)) ?: key
            Row(Modifier.semantics { selected = on }.tap(name) { pick(key) }
                .box(if (on) theme.highlight else theme.surface, if (on && theme.isDark) theme.highlight else theme.outline, CircleShape)
                .heightIn(min = 36.dp).padding(horizontal = 14.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                T(short, Type.subMedium, color, lines = 1)
                // A dot on days that already have something planned.
                if (Store.data.planned(key).isNotEmpty()) Box(Modifier.size(5.dp).background(color, CircleShape))
            }
        }
    }
}

/** What the chosen day has so far, folded away so searching stays close. */
@Composable
private fun PlanSoFar(day: String, open: Boolean, toggle: () -> Unit, edit: (FoodEntry) -> Unit) {
    val theme = LocalTheme.current
    val entries = Store.data.planned(day).sortedBy { it.slot }
    if (entries.isEmpty()) return
    val turn by animateFloatAsState(if (open) 180f else 0f, label = "turn")
    Column {
        Row(Modifier.heightIn(min = 44.dp).tap(scale = 0.98f, action = toggle), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            T("${entries.size} planned", Type.headline, modifier = Modifier.weight(1f))
            T("${big(entries.sumOf { it.calories })} of ${big(Store.data.settings.calorieGoal)} Cals", Type.sub, theme.secondary)
            Icon("down", 16.dp, theme.ink, Modifier.rotate(turn))
        }
        if (open) for (entry in entries) key(entry.id) {
            Line()
            Row(verticalAlignment = Alignment.CenterVertically) {
                FoodLine(entry.kind, entry.name, "${entry.slot.name}, ${entry.calories} Cals", Modifier.weight(1f)) { edit(entry) }
                IconButton("close", "Remove ${entry.name} from the plan", 16.dp) { Store.change { removeFood(entry.id) } }
            }
        }
    }
}

@Composable
private fun ToolButton(icon: String, title: String, modifier: Modifier, action: () -> Unit) {
    val theme = LocalTheme.current
    Column(modifier.tap(action = action).box(if (theme.isDark || theme.flat) theme.card else theme.surface, if (theme.isDark) theme.card else theme.outline, RoundedCornerShape(20.dp)).height(62.dp),
        Arrangement.spacedBy(7.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) { Icon(icon, 26.dp, theme.ink); T(title, Type.foot, theme.ink, lines = 1) }
}

private fun LazyListScope.empty(text: String) = item("empty") { T(text, color = LocalTheme.current.secondary, modifier = Modifier.padding(vertical = 14.dp)) }
private fun LazyListScope.section(title: String, detail: String? = null) = item("section-$title") { Box(Modifier.padding(top = 18.dp, bottom = 2.dp)) { SectionTitle(title, detail) } }
private fun <V> LazyListScope.rows(list: List<V>, id: (V) -> String, row: @Composable (V) -> Unit) =
    itemsIndexed(list, { _, one -> id(one) }) { i, one -> Column { row(one); if (i < list.size - 1) Line() } }

@Composable
private fun Found(food: FoodItem, open: () -> Unit, add: () -> Unit) =
    Found(food.kind, food.name, listOfNotNull(food.brand, food.usual.label, "${food.usualCalories} Cals"), open, add)

@Composable
private fun Found(kind: FoodKind, name: String, detail: List<String>, open: () -> Unit, add: () -> Unit) =
    Row(verticalAlignment = Alignment.CenterVertically) {
        FoodLine(kind, name, detail.joinToString(), Modifier.weight(1f), open = open); AddButton("Add $name", add)
    }

/** One menu item. The + adds it straight away, or asks for the size first. */
@Composable
private fun DishRow(dish: FastFood.Dish, showsChain: Boolean, open: () -> Unit, add: (FoodItem) -> Unit) {
    var asking by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        FoodLine(dish.kind, dish.name, if (showsChain) "${dish.chain}, ${dish.calories}" else dish.calories, Modifier.weight(1f), open = open)
        Box {
            AddButton("Add ${dish.name}") { if (dish.sizes.size == 1) add(dish.sizes[0]) else asking = true }
            DropdownMenu(asking, { asking = false }) {
                for (size in dish.sizes) DropdownMenuItem({ T("${size.usual.label}, ${size.per100.kcal.roundToInt()} Cals") }, { asking = false; add(size) })
            }
        }
    }
}

/** A chain's whole menu. */
@Composable
private fun MenuSheet(chain: FastFood.Chain, meal: Meal, day: String, single: Boolean, onSave: (FoodEntry) -> Unit) {
    val theme = LocalTheme.current
    val close = LocalClose.current
    var query by remember { mutableStateOf("") }
    var drinks by remember { mutableStateOf(false) }
    var chosen by remember { mutableStateOf<FoodItem?>(null) }
    var added by remember { mutableIntStateOf(0) }
    val hasDrinks = chain.dishes.any { it.kind == FoodKind.Drink }
    val dishes = remember(query, drinks) {
        if (query.isBlank()) chain.dishes.filter { !hasDrinks || (it.kind == FoodKind.Drink) == drinks } else FastFood.search(query, chain, 80)
    }
    fun save(entry: FoodEntry) { onSave(entry); if (single) close() else added++ }
    Box(Modifier.fillMaxSize()) {
        Column {
            SheetTop(chain.name)
            LazyColumn(Modifier.fillMaxSize().imePadding(), contentPadding = PaddingValues(20.dp, 16.dp, 20.dp, 110.dp)) {
                item("top") {
                    Column(Modifier.padding(bottom = 12.dp), Arrangement.spacedBy(16.dp)) {
                        SearchBox("Search the menu", query, { query = it })
                        if (hasDrinks && query.isBlank()) Choices(listOf(false to "Food", true to "Drinks"), drinks) { drinks = it }
                        if (dishes.isEmpty()) T("Nothing on this menu matches.", color = theme.secondary)
                    }
                }
                rows(dishes, { it.id }) { dish -> DishRow(dish, false, { chosen = dish.usual }) { save(FoodEntry.of(it, meal = meal, day = day)) } }
                item("source") { Note(chain.source, Modifier.padding(top = 16.dp)) }
            }
        }
        DoneBar(added, "added")
    }
    chosen?.let { food -> Sheet({ chosen = null }) { PortionSheet(food, meal, day, onSave = ::save) } }
}

// How much

/** Opens the right editor for a food that's logged or planned. */
@Composable
fun EntrySheet(entry: FoodEntry) {
    val food = entry.food
    if (entry.items != null) MealForm(entry) else if (food != null) PortionSheet(food, entry.slot, entry.day, entry) else QuickForm(entry)
}

/** [old] is the entry being changed. With [onSave] the result goes there instead of the diary. */
@Composable
fun PortionSheet(food: FoodItem, start: Meal, day: String, old: FoodEntry? = null, button: String = "Add", onSave: ((FoodEntry) -> Unit)? = null) {
    val theme = LocalTheme.current
    val close = LocalClose.current
    var item by remember { mutableStateOf(food) }
    var portion by remember { mutableStateOf(old?.portion ?: food.usual) }
    var amount by remember { mutableDoubleStateOf(old?.amount ?: 1.0) }
    var meal by remember { mutableStateOf(start) }
    var picking by remember { mutableStateOf(false) }
    val sizes = remember(food) { FastFood.sizes(food) }
    val now = item.per100 * (portion.grams * amount / 100)
    val logged = old != null && Store.data.isLogged(old.id)

    /** Switching to grams starts from the amount you already had. */
    fun pick(new: Portion) {
        val grams = portion.grams * amount
        amount = when {
            new == Portion.GRAM -> grams.roundToInt().toDouble()
            new == Portion.OUNCE -> (grams / new.grams * 10).roundToInt() / 10.0
            portion.isWeight -> 1.0
            else -> amount
        }
        portion = new
    }

    Column(Modifier.fillMaxSize()) {
        SheetTop(if (old == null) "Add food" else "Edit food") {
            val saved = Store.data.isSaved(item)
            IconButton(if (saved) "star-on" else "star", if (saved) "Remove from saved" else "Save this food") { Store.change { toggleSaved(item) } }
        }
        Column(Modifier.weight(1f).scrolls().imePadding().navigationBarsPadding().padding(22.dp), Arrangement.spacedBy(22.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(food.kind.icon, 48.dp, theme.ink)
                Column { T(food.name, Type.title); food.brand?.let { T(it, color = theme.secondary) } }
            }
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (maxOf(sizes.size, food.choices.size) > 1) Box {
                    Row(Modifier.fillMaxWidth().tap("${if (sizes.size > 1) "Size" else "Portion"}, ${portion.title}", 0.98f) { picking = true }
                        .box(theme.surface, theme.outline, RoundedCornerShape(18.dp)).heightIn(min = 48.dp).padding(18.dp, 10.dp), verticalAlignment = Alignment.CenterVertically) {
                        T(portion.title, Type.headline, modifier = Modifier.weight(1f), lines = 2); Icon("down", 16.dp)
                    }
                    DropdownMenu(picking, { picking = false }) {
                        if (sizes.size > 1) for (size in sizes) DropdownMenuItem({ T("${size.usual.label}, ${size.per100.kcal.roundToInt()} Cals") }, { item = size; portion = size.usual; picking = false })
                        else for (choice in food.choices) DropdownMenuItem({ T(choice.title) }, { pick(choice); picking = false })
                    }
                }
                AmountRow(amount, portion.isWeight) { amount = it }
            }
            if (onSave == null || old != null && logged) MealChoices(meal) { meal = it }
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                T(big(now.kcal.roundToInt()), Type.big); T("Cals", Type.section, theme.secondary, Modifier.padding(bottom = 2.dp))
            }
            NutrientLines(now)
            FlatButton(if (logged) "Save" else button, Modifier.fillMaxWidth(), enabled = amount > 0) {
                val entry = FoodEntry.of(item, portion, amount, meal, old?.day ?: day).let { if (old != null) it.copy(id = old.id) else it }
                if (onSave != null) onSave(entry) else Store.change { log(entry, Store.today) }
                close()
            }
            if (old != null && logged) TextButton({ Store.change { removeFood(old.id) }; close() }, Modifier.fillMaxWidth()) {
                T("Delete", Type.headline, if (theme.isDark) theme.urgent else androidx.compose.ui.graphics.Color(0xFFC42B2B))
            }
            when (food.source) {
                FoodSource.Menu -> FastFood.source(food)?.let { Note(it) }
                FoodSource.Usda -> Note("From the USDA food database.")
                FoodSource.OpenFoodFacts -> Note("From Open Food Facts, where anyone can add products. Check it against the label.")
                FoodSource.Mine -> {}
            }
        }
    }
}

/** How many: a number to type, one more or less, and the fractions recipes use. */
@Composable
private fun AmountRow(amount: Double, weighed: Boolean, change: (Double) -> Unit) {
    val theme = LocalTheme.current
    val focus = LocalFocusManager.current
    @Composable fun step(icon: String, label: String, action: () -> Unit) =
        Box(Modifier.tap(label, 0.88f) { focus.clearFocus(); action() }.size(54.dp).box(theme.surface, theme.outline, CircleShape), Alignment.Center) { Icon(icon, 22.dp, theme.ink) }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            step("minus", "Less") { change(maxOf(0.0, amount - if (weighed) 10 else 1)) }
            Box(Modifier.weight(1f).box(theme.surface, theme.outline, RoundedCornerShape(18.dp)).heightIn(min = 48.dp), Alignment.Center) {
                NumberInput(amount, "Amount", change, Modifier.fillMaxWidth(), Type.section.copy(textAlign = TextAlign.Center), { if (weighed) num(it) else Amount.text(it) })
            }
            step("plus", "More") { change(amount + if (weighed) 10 else 1) }
        }
        if (!weighed) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for ((value, text) in Amount.parts) {
                val on = abs(amount - floor(amount) - value) < 0.006
                Box(Modifier.weight(1f).semantics { selected = on }.tap("And $text") { focus.clearFocus(); change(floor(amount) + if (on) 0.0 else value) }
                    .box(if (on) theme.highlight else theme.surface, if (on && theme.isDark) theme.highlight else theme.outline, CircleShape).height(42.dp), Alignment.Center) {
                    T(text, Type.section, if (on) theme.onHighlight else theme.ink)
                }
            }
        }
    }
}

@Composable
private fun NutrientLines(n: Nutrients) = Column {
    @Composable fun line(name: String, value: Double?, unit: String, quiet: Boolean = true) {
        if (value == null) return
        val color = if (quiet) LocalTheme.current.secondary else LocalTheme.current.ink
        if (name != "Protein") Line()
        Row(Modifier.heightIn(min = 42.dp), verticalAlignment = Alignment.CenterVertically) {
            T(name, if (quiet) Type.body else Type.headline, color, Modifier.weight(1f)); T("${num(value, if (unit == "mg") 0 else 1)} $unit", if (quiet) Type.body else Type.headline, color)
        }
    }
    line("Protein", n.protein, "g", false); line("Carbs", n.carbs, "g", false); line("Fat", n.fat, "g", false)
    line("Fibre", n.fiber, "g"); line("Sugar", n.sugar, "g"); line("Saturated fat", n.satFat, "g"); line("Sodium", n.sodium, "mg")
}

// Typed in by hand

@Composable
fun QuickForm(start: FoodEntry, onSave: ((FoodEntry) -> Unit)? = null) {
    val theme = LocalTheme.current
    var entry by remember { mutableStateOf(start) }
    var more by remember { mutableStateOf(start.nutrients) }
    var open by remember { mutableStateOf(false) }
    var keep by remember { mutableStateOf(false) }
    val exists = remember { Store.data.isLogged(start.id) }
    SheetFrame(
        if (exists) "Edit food" else "Quick add", if (exists) "Save" else "Add food", canSave = entry.name.isNotBlank(),
        delete = if (exists) ({ Store.change { removeFood(entry.id) } }) else null,
        save = {
            var saved = entry.copy(name = entry.name.trim())
                .with(Nutrients(entry.calories.toDouble(), entry.protein.toDouble(), entry.carbs.toDouble(), entry.fat.toDouble(), more.fiber, more.sugar, more.satFat, more.sodium))
            if (!exists) {
                // Kept as a food, so it can be logged again by the serving.
                val item = FoodItem("mine-${saved.id}", saved.name, null, saved.kind, saved.nutrients, listOf(Portion("1 serving", 100.0)), FoodSource.Mine)
                saved = saved.copy(food = item, portion = item.usual, amount = 1.0)
                if (keep) Store.change { toggleSaved(item) }
            }
            if (onSave != null) onSave(saved) else Store.change { log(saved, Store.today) }
        },
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            for (kind in FoodKind.entries) {
                val on = kind == entry.kind
                val color = if (on) theme.onHighlight else theme.ink
                Column(Modifier.weight(1f).semantics { selected = on }.tap { entry = entry.copy(kind = kind) }
                    .then(if (on) Modifier.box(theme.highlight, theme.outline, RoundedCornerShape(20.dp)) else Modifier).height(66.dp),
                    Arrangement.spacedBy(5.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) { Icon(kind.icon, 34.dp, color); T(kind.label, Type.foot, color, lines = 1) }
            }
        }
        Field("What did you have?", "Chicken wrap", entry.name) { entry = entry.copy(name = it) }
        Column {
            NumberRow("Calories", entry.calories, " ") { entry = entry.copy(calories = it) }; Line()
            NumberRow("Protein", entry.protein, "g") { entry = entry.copy(protein = it) }; Line()
            NumberRow("Carbs", entry.carbs, "g") { entry = entry.copy(carbs = it) }; Line()
            NumberRow("Fat", entry.fat, "g") { entry = entry.copy(fat = it) }
        }
        MealChoices(entry.slot) { entry = entry.copy(meal = it) }
        Column {
            Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).tap(scale = 0.98f) { open = !open }, verticalAlignment = Alignment.CenterVertically) {
                T("More from the label", Type.headline, modifier = Modifier.weight(1f)); Icon("down", 16.dp, theme.ink, Modifier.rotate(if (open) 180f else 0f))
            }
            if (open) {
                fun some(n: Int) = if (n > 0) n.toDouble() else null
                NumberRow("Fibre", (more.fiber ?: 0.0).roundToInt(), "g") { more = more.copy(fiber = some(it)) }; Line()
                NumberRow("Sugar", (more.sugar ?: 0.0).roundToInt(), "g") { more = more.copy(sugar = some(it)) }; Line()
                NumberRow("Saturated fat", (more.satFat ?: 0.0).roundToInt(), "g") { more = more.copy(satFat = some(it)) }; Line()
                NumberRow("Sodium", (more.sodium ?: 0.0).roundToInt(), "mg") { more = more.copy(sodium = some(it)) }
            }
        }
        if (!exists) Toggle("Keep in my saved foods", keep) { keep = it }
    }
}

// Several foods as one

/** Builds a meal for the diary, or with [saved] a meal or recipe to keep. */
@Composable
fun MealForm(entry: FoodEntry? = null, saved: SavedMeal? = null, onSave: ((FoodEntry) -> Unit)? = null) {
    val theme = LocalTheme.current
    var items by remember { mutableStateOf(entry?.items ?: saved?.items.orEmpty()) }
    var name by remember { mutableStateOf(saved?.name ?: entry?.name?.takeIf { it != FoodEntry.name(items) }.orEmpty()) }
    var meal by remember { mutableStateOf(entry?.slot ?: Meal.Snacks) }
    var servings by remember { mutableDoubleStateOf(saved?.servings ?: 1.0) }
    var keep by remember { mutableStateOf(false) }
    var adding by remember { mutableStateOf(false) }
    var changing by remember { mutableStateOf<FoodEntry?>(null) }
    val exists = remember { if (saved != null) Store.data.savedMeals.any { it.id == saved.id } else entry != null && Store.data.isLogged(entry.id) }
    val total = items.total()
    fun replace(old: FoodEntry, new: FoodEntry) { items = items.map { if (it.id == old.id) new.copy(id = old.id) else it } }

    SheetFrame(
        when { exists -> "Edit meal"; saved != null -> "New meal"; else -> "Build a meal" },
        when { saved != null -> "Save meal"; items.isEmpty() -> "Add meal"; else -> "${if (exists) "Save" else "Add meal"}, ${big(total.kcal.roundToInt())} Cals" },
        canSave = items.isNotEmpty() && (saved == null || name.isNotBlank()),
        delete = if (!exists) null else ({ Store.change { if (saved != null) copy(savedMeals = savedMeals.filter { it.id != saved.id }) else removeFood(entry!!.id) } }),
        save = {
            if (saved != null) Store.change { save(saved.copy(name = name.trim(), servings = servings, items = items)) }
            else {
                val made = FoodEntry.of(items, name, meal, entry!!.day, entry.id)
                if (keep) Store.change { save(SavedMeal(name = made.name, items = items)) }
                if (onSave != null) onSave(made) else Store.change { log(made, Store.today) }
            }
        },
    ) {
        Field(if (saved != null) "Name" else "Name (optional)", if (items.isEmpty()) "Egg white sandwich" else FoodEntry.name(items), name) { name = it }
        Column {
            SectionTitle("Foods", if (items.isEmpty()) null else "${big(total.kcal.roundToInt())} Cals")
            for (item in items) key(item.id) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    FoodLine(item.kind, item.name, listOfNotNull(item.detail, "${item.calories} Cals").joinToString(), Modifier.weight(1f)) { changing = item }
                    IconButton("close", "Remove ${item.name}", 16.dp) { items = items.filter { it.id != item.id } }
                }
                Line()
            }
            FlatButton("Add food", Modifier.fillMaxWidth().padding(top = 10.dp), "plus", quiet = true, height = 44.dp) { adding = true }
        }
        if (saved != null) Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Stepper("Makes", if (servings == 1.0) "1 serving" else "${num(servings)} servings", { servings = maxOf(1.0, servings - 1) }) { servings = minOf(24.0, servings + 1) }
            val each = total * (1 / servings)
            Note("${each.kcal.roundToInt()} Cals and ${each.protein.roundToInt()} g protein each")
        } else {
            if (items.isNotEmpty()) NutrientLines(total)
            MealChoices(meal) { meal = it }
            if (!exists) Toggle("Keep in my meals", keep) { keep = it }
        }
    }
    if (adding) Sheet({ adding = false }) { FoodPicker(entry?.day ?: Store.today, meal, "Add to meal", several = true) { new -> items = items + (new.items ?: listOf(new)) } }
    changing?.let { item ->
        Sheet({ changing = null }) {
            val food = item.food
            if (food != null) PortionSheet(food, meal, item.day, item, "Done") { replace(item, it) } else QuickForm(item) { replace(item, it) }
        }
    }
}

// Barcode

@Composable
private fun BarcodeSheet(meal: Meal, day: String, onSave: (FoodEntry) -> Unit) {
    val theme = LocalTheme.current
    val close = LocalClose.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var code by remember { mutableStateOf("") }
    var looking by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf<String?>(null) }
    var missing by remember { mutableStateOf(false) }
    var food by remember { mutableStateOf<FoodItem?>(null) }
    var byHand by remember { mutableStateOf(false) }

    fun look(digits: String) {
        if (looking) return
        looking = true; note = null; missing = false
        scope.launch {
            val answer = withContext(Dispatchers.IO) { runCatching { OpenFoodFacts.product(digits) } }
            looking = false
            food = answer.getOrNull()
            if (food == null) {
                missing = answer.isSuccess
                note = if (missing) "Nobody has added this product to Open Food Facts yet." else "Couldn't reach Open Food Facts. Check your connection and try again."
            }
        }
    }
    /** Google's own scanner, so Trackr never needs the camera itself. */
    fun scan() {
        val options = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(Barcode.FORMAT_EAN_13, Barcode.FORMAT_EAN_8, Barcode.FORMAT_UPC_A, Barcode.FORMAT_UPC_E).enableAutoZoom().build()
        runCatching {
            GmsBarcodeScanning.getClient(context, options).startScan()
                .addOnSuccessListener { found -> found.rawValue?.let { code = it; look(it) } }
                .addOnFailureListener { note = "The scanner didn't open. The first time, it needs a moment online to download. You can type the number instead." }
        }.onFailure { note = "The scanner isn't available on this phone. Type the number under the barcode instead." }
    }

    Column(Modifier.fillMaxSize()) {
        SheetTop("Scan a barcode")
        Column(Modifier.scrolls().imePadding().padding(22.dp), Arrangement.spacedBy(18.dp)) {
            FlatButton("Open the scanner", Modifier.fillMaxWidth(), "barcode") { scan() }
            if (looking) Box(Modifier.fillMaxWidth(), Alignment.Center) { CircularProgressIndicator(Modifier.size(26.dp), strokeWidth = 3.dp) }
            note?.let { T(it); if (missing) FlatButton("Add it by hand", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { byHand = true } }
            Column(Modifier.fillMaxWidth().box(theme.surface, theme.outline, RoundedCornerShape(18.dp)).padding(16.dp, 9.dp), Arrangement.spacedBy(2.dp)) {
                T("Or type the number", Type.foot, theme.secondary)
                BasicTextField(code, { code = it.filter(Char::isDigit).take(14) }, Modifier.fillMaxWidth().semantics { contentDescription = "Barcode number" }, singleLine = true,
                    textStyle = Type.headline.copy(color = theme.ink), cursorBrush = SolidColor(theme.accentText),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number, imeAction = ImeAction.Search), keyboardActions = KeyboardActions { look(code) })
            }
            FlatButton("Look it up", Modifier.fillMaxWidth(), quiet = true, enabled = code.length >= 6 && !looking) { look(code) }
        }
    }
    food?.let { item -> Sheet({ food = null }) { PortionSheet(item, meal, day) { onSave(it); close() } } }
    if (byHand) Sheet({ byHand = false }) { QuickForm(remember { FoodEntry(day = day, meal = meal) }) { onSave(it); close() } }
}

// Goals

@Composable
fun GoalForm() {
    val settings = Store.data.settings
    var body by remember { mutableStateOf(settings.body) }
    val inKg = settings.weightInKg
    var kg by remember { mutableDoubleStateOf(Store.data.weights.lastOrNull()?.kg ?: 0.0) }
    val inches = (body.cm / 2.54).roundToInt()
    fun tall(new: Int) { body = body.copy(cm = new.coerceIn(48, 95) * 2.54) }
    val ok = kg in 35.0..350.0
    SheetFrame("Work out my goals", "Use these goals", canSave = ok, save = {
        val goals = body.goals(kg)
        Store.change { copy(settings = this.settings.copy(body = body, calorieGoal = goals.calories, proteinGoal = goals.protein, carbsGoal = goals.carbs, fatGoal = goals.fat)).logWeight(kg, Store.today) }
    }) {
        Choices(listOf(BodyInfo.Sex.Male to "Male", BodyInfo.Sex.Female to "Female"), body.sex) { body = body.copy(sex = it) }
        Column {
            Stepper("Age", "${body.age}", { body = body.copy(age = maxOf(18, body.age - 1)) }) { body = body.copy(age = minOf(90, body.age + 1)) }; Line()
            Stepper("Height", "${inches / 12} ft ${inches % 12} in", { tall(inches - 1) }) { tall(inches + 1) }; Line()
            Row(Modifier.heightIn(min = 52.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                T("Weight", Type.headline, modifier = Modifier.weight(1f))
                val theme = LocalTheme.current
                Box(Modifier.width(76.dp).box(theme.surface, theme.outline, RoundedCornerShape(12.dp)).padding(8.dp, 7.dp), Alignment.Center) {
                    NumberInput(if (inKg) kg else kg * 2.20462, "Weight", { kg = if (inKg) it else it / 2.20462 }, Modifier.fillMaxWidth(), show = { num(it, 1) })
                }
                Box(Modifier.width(104.dp)) { Choices(listOf(false to "lb", true to "kg"), inKg) { Store.settings { copy(weightInKg = it) } } }
            }
        }
        @Composable fun <V> pick(title: String, options: List<Pair<V, String>>, value: V, change: (V) -> Unit) =
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { T(title, Type.headline); for (two in options.chunked(2)) Choices(two, value, change) }
        pick("How active are you, not counting workouts?", BodyInfo.Activity.entries.map { it to it.label }, body.activity) { body = body.copy(activity = it) }
        pick("What do you want to do?", BodyInfo.Aim.entries.map { it to it.label }, body.aim) { body = body.copy(aim = it) }
        if (ok) Card {
            val goals = body.goals(kg)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { T("${big(goals.calories)} Cals a day", Type.big); T("${goals.protein} g protein, ${goals.carbs} g carbs, ${goals.fat} g fat") }
        }
        Note("An estimate from the Mifflin-St Jeor formula. You can change any number yourself on the You tab. If you have a health condition, check with a doctor or dietitian first.")
    }
}
