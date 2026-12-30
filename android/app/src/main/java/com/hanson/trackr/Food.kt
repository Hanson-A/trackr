package com.hanson.trackr

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.Normalizer
import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.roundToInt

// Food, in the same format and with the same rules as the iPhone app.

/** Up to [digits] decimals, without the zeros at the end. */
fun num(n: Double, digits: Int = 2): String =
    String.format(Locale.US, "%.${digits}f", n).let { if ('.' in it) it.trimEnd('0').trimEnd('.') else it }

fun big(n: Int): String = String.format(Locale.US, "%,d", n)

@Serializable
data class Nutrients(
    val kcal: Double = 0.0, val protein: Double = 0.0, val carbs: Double = 0.0, val fat: Double = 0.0,
    val fiber: Double? = null, val sugar: Double? = null, val satFat: Double? = null,
    /** Milligrams. */
    val sodium: Double? = null,
) {
    operator fun times(x: Double) = Nutrients(kcal * x, protein * x, carbs * x, fat * x, fiber?.times(x), sugar?.times(x), satFat?.times(x), sodium?.times(x))
    operator fun plus(b: Nutrients): Nutrients {
        fun sum(x: Double?, y: Double?) = if (x == null && y == null) null else (x ?: 0.0) + (y ?: 0.0)
        return Nutrients(kcal + b.kcal, protein + b.protein, carbs + b.carbs, fat + b.fat, sum(fiber, b.fiber), sum(sugar, b.sugar), sum(satFat, b.satFat), sum(sodium, b.sodium))
    }
}

fun Iterable<FoodEntry>.total(): Nutrients = fold(Nutrients()) { sum, entry -> sum + entry.nutrients }

object Amount {
    val parts = listOf(0.25 to "¼", 1.0 / 3 to "⅓", 0.5 to "½", 2.0 / 3 to "⅔", 0.75 to "¾")
    fun text(n: Double): String {
        val whole = floor(n)
        val part = parts.firstOrNull { abs(n - whole - it.first) < 0.006 } ?: return num(n)
        return (if (whole > 0) whole.toInt().toString() else "") + part.second
    }
}

@Serializable
data class Portion(val label: String, val grams: Double) {
    val isWeight: Boolean get() = this == GRAM || this == OUNCE
    val title: String get() = if (this == GRAM) "grams" else if (this == OUNCE) "ounces" else label

    fun text(amount: Double): String {
        if (isWeight) return "${num(amount)} $label"
        if (amount == 1.0) return label
        val n = Amount.text(amount)
        if (!label.startsWith("1 ")) return "$n x $label"
        // "3⅓ cups" rather than "3⅓ x cup"
        val words = label.drop(2).split(" ").toMutableList()
        if (words.first() !in counted) return "$n x ${label.drop(2)}"
        if (amount > 1) words[0] = words[0] + "s"
        return "$n ${words.joinToString(" ")}"
    }

    companion object {
        val GRAM = Portion("g", 1.0)
        val OUNCE = Portion("oz", 28.35)
        private val counted = setOf("cup", "slice", "piece", "serving", "scoop", "bowl", "can", "bottle", "bar")
    }
}

@Serializable
enum class FoodKind(val label: String, val icon: String) {
    @SerialName("meal") Meal("Meal", "bowl"), @SerialName("fastFood") FastFood("Fast food", "burger"),
    @SerialName("snack") Snack("Snack", "chips"), @SerialName("fruit") Fruit("Fruit", "apple"), @SerialName("drink") Drink("Drink", "soda"),
}

@Serializable
enum class Meal {
    @SerialName("breakfast") Breakfast, @SerialName("lunch") Lunch, @SerialName("dinner") Dinner, @SerialName("snacks") Snacks;
    companion object {
        fun at(hour: Int) = when (hour) { in 4..10 -> Breakfast; in 11..15 -> Lunch; in 17..21 -> Dinner; else -> Snacks }
    }
}

@Serializable
enum class FoodSource {
    @SerialName("usda") Usda, @SerialName("openFoodFacts") OpenFoodFacts, @SerialName("mine") Mine, @SerialName("menu") Menu
}

@Serializable
data class FoodItem(
    val id: String = newId(),
    val name: String = "",
    val brand: String? = null,
    val kind: FoodKind = FoodKind.Meal,
    val per100: Nutrients = Nutrients(),
    val portions: List<Portion> = emptyList(),
    val source: FoodSource = FoodSource.Usda,
    val isCommon: Boolean? = null,
) {
    /** Foods typed in by hand or off a menu are per serving, so weighing them makes no sense. */
    val choices: List<Portion> get() = if (source == FoodSource.Mine || source == FoodSource.Menu) portions else portions + Portion.GRAM + Portion.OUNCE
    val usual: Portion get() = portions.firstOrNull() ?: Portion("100 g", 100.0)
    val usualCalories: Int get() = (per100.kcal * usual.grams / 100).roundToInt()
}

@Serializable
data class FoodEntry(
    val id: String = newId(),
    val day: String = "",
    val name: String = "",
    val kind: FoodKind = FoodKind.Meal,
    val calories: Int = 0, val protein: Int = 0, val carbs: Int = 0, val fat: Int = 0,
    val meal: Meal? = null,
    /** Everything on the label, before rounding. */
    val full: Nutrients? = null,
    /** What it was made from, so the amount can be changed later. */
    val food: FoodItem? = null,
    val portion: Portion? = null,
    val amount: Double? = null,
    /** The foods in a meal that was logged as one thing. */
    val items: List<FoodEntry>? = null,
    /** Came from the plan, so its tick can be taken back. */
    val fromPlan: Boolean? = null,
    /** The repeating plan that put it there. */
    val planID: String? = null,
) {
    val slot: Meal get() = meal ?: Meal.Snacks
    val nutrients: Nutrients get() = full ?: Nutrients(calories.toDouble(), protein.toDouble(), carbs.toDouble(), fat.toDouble())
    fun with(n: Nutrients) = copy(full = n, calories = n.kcal.roundToInt(), protein = n.protein.roundToInt(), carbs = n.carbs.roundToInt(), fat = n.fat.roundToInt())

    /** The same food in a different amount. */
    fun scaled(x: Double): FoodEntry =
        copy(id = newId(), amount = amount?.times(x), items = items?.map { it.scaled(x) }).with(nutrients * x)

    val amountText: String?
        get() {
            if (items != null) return if (items.size == 1) "1 food" else items.joinToString { it.name }
            return portion?.text(amount ?: return null)
        }

    /** The line under the name: where it's from if it's off a menu, and how much. */
    val detail: String?
        get() {
            val brand = food?.brand
            if (food?.source != FoodSource.Menu || brand == null) return amountText
            return if (amountText == "1 serving") brand else listOfNotNull(brand, amountText).joinToString()
        }

    companion object {
        fun of(food: FoodItem, portion: Portion = food.usual, amount: Double = 1.0, meal: Meal, day: String) =
            FoodEntry(day = day, name = food.name, kind = food.kind, meal = meal, food = food, portion = portion, amount = amount)
                .with(food.per100 * (portion.grams * amount / 100))

        /** Several foods as one line in the diary. */
        fun of(items: List<FoodEntry>, name: String = "", meal: Meal, day: String, id: String = newId()) =
            FoodEntry(id = id, day = day, name = name.trim().ifEmpty { name(items) }, meal = meal, items = items).with(items.total())

        /** "Egg white and 2 more", for meals without a name. */
        fun name(items: List<FoodEntry>): String = when (items.size) {
            0 -> "Meal"
            1 -> items[0].name
            2 -> "${items[0].name} and ${items[1].name.replaceFirstChar { it.lowercase() }}"
            else -> "${items[0].name} and ${items.size - 1} more"
        }
    }
}

/** Several foods logged together, like a recipe or a usual breakfast. */
@Serializable
data class SavedMeal(val id: String = newId(), val name: String = "", val servings: Double = 1.0, val items: List<FoodEntry> = emptyList()) {
    val perServing: Nutrients get() = items.total() * (1 / maxOf(0.25, servings))
    val food: FoodItem get() = FoodItem(PREFIX + id, name, null, FoodKind.Meal, perServing, listOf(Portion("1 serving", 100.0)), FoodSource.Mine)
    companion object { const val PREFIX = "meal-" }
}

@Serializable
data class WeightEntry(val day: String, val kg: Double, val fromHealth: Boolean? = null)

/** What the goal calculator needs. */
@Serializable
data class BodyInfo(val sex: Sex = Sex.Male, val age: Int = 25, val cm: Double = 175.0, val activity: Activity = Activity.Light, val aim: Aim = Aim.Keep,
                    /** Pounds a week, below zero to lose. Null in files from before 0.4, which had a fixed list. */
                    val pace: Double? = null) {
    companion object {
        /** The fastest the app will plan for, either way. */
        const val FASTEST_LOSS = 2.0
        const val FASTEST_GAIN = 1.0
        const val POUNDS_IN_KG = 2.20462
    }
    val weekly: Double get() = (pace ?: (aim.calories / 500)).coerceIn(-FASTEST_LOSS, FASTEST_GAIN)
    val lowest: Double get() = if (sex == Sex.Male) 1500.0 else 1200.0
    /** What you'd eat to stay the same. */
    fun upkeep(kg: Double) = (10 * kg + 6.25 * cm - 5 * age + if (sex == Sex.Male) 5 else -161) * activity.factor
    /** The pace that's left when the calories can't go any lower. */
    fun realPace(kg: Double) = (maxOf(lowest, upkeep(kg) + weekly * 500) - upkeep(kg)) / 500

    @Serializable enum class Sex { @SerialName("male") Male, @SerialName("female") Female }
    @Serializable enum class Activity(val label: String, val factor: Double, val detail: String) {
        @SerialName("low") Low("Mostly sitting", 1.2, "A desk job or classes, and little or no exercise. Under 5,000 steps a day."),
        @SerialName("light") Light("Lightly active", 1.375, "On your feet part of the day, or light exercise 1 to 3 days a week. About 5,000 to 7,500 steps."),
        @SerialName("active") Active("Active", 1.55, "On the move most of the day, or a proper workout 3 to 5 days a week. About 7,500 to 12,500 steps."),
        @SerialName("high") High("Very active", 1.725, "A physical job, or hard training 6 to 7 days a week. Over 12,500 steps."),
    }
    /** About 3,500 calories to a pound. */
    @Serializable enum class Aim(val label: String, val calories: Double) {
        @SerialName("lose") Lose("Lose 1 lb a week", -500.0), @SerialName("slowLose") SlowLose("Lose 0.5 lb a week", -250.0),
        @SerialName("keep") Keep("Stay the same", 0.0), @SerialName("gain") Gain("Gain 0.5 lb a week", 250.0),
    }
    data class Goals(val calories: Int, val protein: Int, val carbs: Int, val fat: Int)

    /** Mifflin-St Jeor for what the body uses, then 1.6 g of protein per kg, 28% fat, and carbs for the rest. */
    fun goals(kg: Double): Goals {
        // About 3,500 calories to a pound, so 500 a day for each pound a week.
        val kcal = (maxOf(lowest, upkeep(kg) + weekly * 500) / 10).roundToInt() * 10
        val protein = (kg * 1.6).roundToInt()
        val fat = (kcal * 0.28 / 9).roundToInt()
        return Goals(kcal, protein, maxOf(0.0, (kcal - protein * 4 - fat * 9) / 4.0).roundToInt(), fat)
    }
}

// The diary and the plan. Planned food is kept apart, so nothing counts it until it's ticked.

fun AppData.foods(day: String) = foods.filter { it.day == day }
fun AppData.planned(day: String) = plannedFoods.filter { it.day == day }
fun AppData.isLogged(id: String) = foods.any { it.id == id } || plannedFoods.any { it.id == id }
fun AppData.isSaved(food: FoodItem) = savedFoods.any { it.id == food.id }
fun AppData.toggleSaved(food: FoodItem) =
    copy(savedFoods = if (isSaved(food)) savedFoods.filter { it.id != food.id } else listOf(food) + savedFoods)

fun AppData.plan(entry: FoodEntry) = copy(plannedFoods = plannedFoods + entry.copy(fromPlan = null))

/** Saves a food where it already is. New food for a day that hasn't come yet goes in the plan. */
fun AppData.log(entry: FoodEntry, today: String): AppData = when {
    foods.any { it.id == entry.id } -> copy(foods = foods.map { if (it.id == entry.id) entry.copy(fromPlan = it.fromPlan) else it })
    plannedFoods.any { it.id == entry.id } -> copy(plannedFoods = plannedFoods.map { if (it.id == entry.id) entry.copy(planID = it.planID) else it })
    entry.day > today -> plan(entry)
    else -> copy(foods = foods + entry)
}

fun AppData.removeFood(id: String) = copy(foods = foods.filter { it.id != id }, plannedFoods = plannedFoods.filter { it.id != id })

/** Ate it: from here on it counts like any other food. */
fun AppData.eat(ids: Set<String>) = copy(
    plannedFoods = plannedFoods.filter { it.id !in ids },
    foods = foods + plannedFoods.filter { it.id in ids }.map { it.copy(fromPlan = true) },
)

/** Takes the tick back. */
fun AppData.uneat(id: String): AppData {
    val entry = foods.firstOrNull { it.id == id } ?: return this
    return copy(foods = foods.filter { it.id != id }).plan(entry)
}

/** Had something else instead. */
fun AppData.swap(old: FoodEntry, new: FoodEntry, today: String) =
    copy(plannedFoods = plannedFoods.filter { it.id != old.id }).log(new.copy(day = old.day, meal = old.slot), today)

/** A week of food that repeats, or two that take turns. */
@Serializable
data class FoodPlan(val id: String = newId(), val start: String, val weeks: Int = 4, val first: List<Item> = emptyList(), val second: List<Item>? = null) {
    /** One food in a plan, on every day or on one weekday (1 is Sunday). */
    @Serializable data class Item(val id: String = newId(), val weekday: Int? = null, val entry: FoodEntry)

    val end: String get() = Day.add(weeks * 7L - 1, start)

    /** The foods for a day, as new entries. The first week starts on the first day, whatever weekday that is. */
    fun foods(day: String): List<FoodEntry> {
        val from = Day.date(start); val date = Day.date(day)
        if (from == null || date == null || day < start || day > end) return emptyList()
        val week = if (java.time.temporal.ChronoUnit.DAYS.between(from, date) / 7 % 2 == 1L) second ?: first else first
        val weekday = date.dayOfWeek.value % 7 + 1
        return week.filter { it.weekday == null || it.weekday == weekday }.map { it.entry.copy(id = newId(), day = day, fromPlan = null, planID = id) }
    }
    companion object { const val LONGEST = 12 }
}

/** Puts a repeating plan on its days. Days that are over, and today once a plan has started, keep what they have. */
fun AppData.save(plan: FoodPlan, today: String): AppData {
    val old = foodPlans.firstOrNull { it.id == plan.id }
    val from = if (old != null && old.start <= today) Day.add(1, today) else today
    return copy(
        plannedFoods = plannedFoods.filter { it.planID != plan.id || it.day < from }
            + (0L until plan.weeks * 7L).map { Day.add(it, plan.start) }.filter { it >= from }.flatMap { plan.foods(it) },
        foodPlans = if (old != null) foodPlans.map { if (it.id == plan.id) plan else it } else foodPlans + plan,
    )
}

fun AppData.deletePlan(id: String, today: String) =
    copy(plannedFoods = plannedFoods.filter { it.planID != id || it.day < today }, foodPlans = foodPlans.filter { it.id != id })

/** Copies foods onto another day as new entries. */
fun AppData.copyFood(entries: List<FoodEntry>, day: String, today: String): AppData =
    entries.fold(this) { data, old -> data.log(old.copy(id = newId(), day = day, fromPlan = null, planID = null), today) }

/** Turns separate foods into one meal, or a meal back into its foods. */
fun AppData.combine(entries: List<FoodEntry>, meal: Meal, day: String): AppData {
    val ids = entries.map { it.id }.toSet()
    return copy(foods = foods.filter { it.id !in ids } + FoodEntry.of(entries.flatMap { it.items ?: listOf(it) }, meal = meal, day = day))
}

fun AppData.split(id: String): AppData {
    fun apart(list: List<FoodEntry>) = list.flatMap { entry ->
        if (entry.id != id || entry.items == null) listOf(entry)
        else entry.items.map { it.copy(id = newId(), day = entry.day, meal = entry.slot, fromPlan = null) }
    }
    return copy(foods = apart(foods), plannedFoods = apart(plannedFoods))
}

/** A saved meal is logged with its foods inside, so they can still be changed. */
fun AppData.opened(entry: FoodEntry): FoodEntry {
    val saved = savedMeals.firstOrNull { it.food.id == entry.food?.id } ?: return entry
    if (saved.servings != 1.0 || saved.items.isEmpty()) return entry
    return FoodEntry.of(saved.items.map { it.scaled(entry.amount ?: 1.0) }, saved.name, entry.slot, entry.day, entry.id)
}

/** Different foods you've logged, newest first. */
fun AppData.recentFoods(): List<FoodEntry> = foods.asReversed().distinctBy { it.name.lowercase() }.take(25)

fun AppData.save(meal: SavedMeal) =
    copy(savedMeals = if (savedMeals.any { it.id == meal.id }) savedMeals.map { if (it.id == meal.id) meal else it } else listOf(meal) + savedMeals)

fun AppData.logWeight(kg: Double, day: String) =
    copy(weights = (weights.filter { it.day != day } + WeightEntry(day, kg)).sortedBy { it.day })

// The food list that ships with the app: USDA data, public domain, works offline.

object FoodList {
    class Row(val item: FoodItem, val words: List<String>, val common: Boolean)

    @Volatile var rows: List<Row> = emptyList()
        private set

    private fun JsonArray.n(i: Int) = this[i].jsonPrimitive.double
    private fun JsonArray.maybe(i: Int) = n(i).takeIf { it >= 0 }

    fun load(text: String) {
        val kinds = listOf(FoodKind.Meal, FoodKind.Snack, FoodKind.Fruit, FoodKind.Drink, FoodKind.FastFood)
        rows = Json.parseToJsonElement(text).jsonArray.map { it.jsonArray }.filter { it.size == 13 }.map { r ->
            val id = r[0].jsonPrimitive.int; val name = r[1].jsonPrimitive.content; val common = r[2].jsonPrimitive.int == 1
            val item = FoodItem(
                "usda-$id", name, null, kinds[r[3].jsonPrimitive.int.coerceIn(0, 4)],
                Nutrients(r.n(4), r.n(5), r.n(6), r.n(7), r.maybe(8), r.maybe(9), r.maybe(10), r.maybe(11)),
                r[12].jsonArray.map { Portion(it.jsonArray[0].jsonPrimitive.content, it.jsonArray[1].jsonPrimitive.double) },
                if (id < 0) FoodSource.OpenFoodFacts else FoodSource.Usda, common,
            )
            Row(item, words(name), common)
        }
    }

    private val marks = Regex("\\p{Mn}+")

    /** Lowercase words with plurals trimmed, so "eggs" finds "egg". */
    fun words(text: String): List<String> =
        Normalizer.normalize(text.lowercase(), Normalizer.Form.NFD).replace(marks, "")
            .map { if (it.isLetterOrDigit() || it == '%') it else ' ' }.joinToString("").split(' ').filter { it.isNotEmpty() }
            .map { w ->
                when {
                    w.length > 4 && w.endsWith("ies") -> w.dropLast(3) + "y"
                    w.length > 4 && w.endsWith("oes") -> w.dropLast(2)
                    w.length > 3 && w.endsWith("s") && !w.endsWith("ss") -> w.dropLast(1)
                    else -> w
                }
            }

    /** Lower is better, null is no match. Whole words beat beginnings of words, everyday foods beat the rest. */
    fun score(wanted: List<String>, words: List<String>, common: Boolean): Double? {
        var score = if (common) 0.0 else 30.0
        for (w in wanted) {
            val whole = words.indexOf(w)
            if (whole >= 0) { score += minOf(whole, 6) * 2; continue }
            val start = words.indexOfFirst { it.startsWith(w) }
            if (start < 0) return null
            score += 8 + minOf(start, 6) * 2
        }
        return score + words.size * 1.5
    }

    fun search(text: String, limit: Int = 40): List<FoodItem> {
        val wanted = words(text)
        if (wanted.isEmpty()) return emptyList()
        return rows.mapNotNull { row -> score(wanted, row.words, row.common)?.let { row.item to it } }.sortedBy { it.second }.take(limit).map { it.first }
    }

    /** The built-in list and the brands together, best match first. */
    fun merge(text: String, found: List<FoodItem>, online: List<FoodItem>): List<FoodItem> {
        if (online.isEmpty()) return found
        val wanted = words(text)
        fun rank(food: FoodItem, i: Int, brand: Boolean): Double {
            val score = score(wanted, words(if (brand) "${food.name} ${food.brand.orEmpty()}" else food.name), brand || food.isCommon == true)
            // Ones without all the words stay in the order they came, after the rest.
            return if (score == null) (if (brand) 100.0 else 200.0) + i else score + if (brand) 3 else 0
        }
        return (found.mapIndexed { i, food -> food to rank(food, i, false) } + online.mapIndexed { i, food -> food to rank(food, i, true) })
            .sortedBy { it.second }.map { it.first }.distinctBy { it.id }
    }

    /** Drops words from the front, usually a brand, until something fits. */
    fun searchLoosely(text: String): List<FoodItem> {
        val all = search(text)
        if (all.isNotEmpty()) return all
        var words = text.split(" ").filter { it.isNotEmpty() }.drop(1)
        var next = emptyList<FoodItem>()
        while (words.isNotEmpty()) {
            // An everyday food is a safer guess than a long name that happens to have the same words.
            val found = search(words.joinToString(" "))
            if (found.firstOrNull()?.isCommon == true) return found
            if (next.isEmpty()) next = found
            words = words.drop(1)
        }
        return next
    }
}

/** Menus of places you eat at, with Canadian numbers from each chain. Works offline. */
object FastFood {
    class Chain(val id: String, val name: String, val source: String, val dishes: List<Dish>)

    /** One thing on the menu, in every size it comes in. */
    class Dish(val id: String, val name: String, val chain: String, val kind: FoodKind, val sizes: List<FoodItem>, val words: List<String>, val chainWords: List<String>) {
        /** Medium when there is one. */
        val usual: FoodItem get() = sizes.firstOrNull { it.usual.label == "Medium" } ?: sizes.firstOrNull { it.usual.label == "Regular" } ?: sizes[0]
        val calories: String
            get() {
                val all = sizes.map { it.per100.kcal.roundToInt() }
                return if (all.min() == all.max()) "${all.min()} Cals" else "${all.min()} to ${all.max()} Cals"
            }
    }

    @Volatile var chains: List<Chain> = emptyList()
        private set
    private var bySize: Map<String, Dish> = emptyMap()

    private val sources = mapOf(
        "mcdonalds" to "Canadian menu numbers from December 2026. Burger and chicken calories were checked against McDonald's Canada.",
        "timhortons" to "From the Tim Hortons Canada nutrition guide, July 2026.",
        "marybrowns" to "From the Mary Brown's nutrition guide, July 2026.",
        "dairyqueen" to "From Dairy Queen Canada's website, December 2026.",
        "pizzadelight" to "From Pizza Delight's nutrition guide, which dates from 2019.",
        "subway" to "From the Subway Canada nutrition guide, April 2026. Subs are as Subway builds them.",
    )
    private val nicknames = mapOf("mcdonalds" to "mcd mcdonald mickey", "timhortons" to "tims tim", "marybrowns" to "mb mary brown", "dairyqueen" to "dq", "pizzadelight" to "pd")
    private fun plain(text: String) = text.replace("'", "").replace("’", "")

    fun load(text: String) {
        val lookup = mutableMapOf<String, Dish>()
        chains = Json.parseToJsonElement(text).jsonArray.map { it.jsonObject }.map { c ->
            val id = c.getValue("id").jsonPrimitive.content; val name = c.getValue("name").jsonPrimitive.content
            val chainWords = FoodList.words(plain(name) + " " + nicknames[id].orEmpty())
            val dishes = c.getValue("items").jsonArray.map { it.jsonObject }.mapNotNull { item ->
                val dish = item.getValue("n").jsonPrimitive.content
                val kind = if (item["d"]?.jsonPrimitive?.int == 1) FoodKind.Drink else FoodKind.FastFood
                val sizes = item.getValue("s").jsonArray.map { it.jsonArray }.filter { it.size == 9 }.map { r ->
                    fun n(i: Int) = r[i].jsonPrimitive.double
                    fun maybe(i: Int) = n(i).takeIf { it >= 0 }
                    val size = r[0].jsonPrimitive.content
                    FoodItem("menu-$id-$dish-$size", dish, name, kind, Nutrients(n(1), n(2), n(3), n(4), maybe(5), maybe(6), maybe(7), maybe(8)),
                        listOf(Portion(size.ifEmpty { "1 serving" }, 100.0)), FoodSource.Menu)
                }
                if (sizes.isEmpty()) null
                else Dish("$id-$dish", dish, name, kind, sizes, FoodList.words(plain(dish)), chainWords).also { made -> sizes.forEach { lookup[it.id] = made } }
            }
            Chain(id, name, sources[id].orEmpty(), dishes)
        }
        bySize = lookup
    }

    /** The other sizes of something you picked. */
    fun sizes(food: FoodItem): List<FoodItem> = if (food.source == FoodSource.Menu) bySize[food.id]?.sizes.orEmpty() else emptyList()
    fun source(food: FoodItem): String? = chains.firstOrNull { it.name == food.brand }?.source

    fun search(text: String, chain: Chain? = null, limit: Int = 40): List<Dish> {
        val wanted = FoodList.words(plain(text))
        if (wanted.isEmpty()) return emptyList()
        return (chain?.dishes ?: chains.flatMap { it.dishes }).mapNotNull { dish ->
            // Words that only name the place still have to leave something to look for.
            val food = wanted.filter { it !in dish.chainWords }
            when {
                food.isEmpty() -> if (chain == null && wanted.joinToString("").length < 3) null else dish to 200.0
                food == dish.words -> dish to -50.0
                else -> FoodList.score(food, dish.words, true)?.let { dish to it }
            }
        }.sortedBy { it.second }.take(limit).map { it.first }
    }

    /** True when the words name one of the places. */
    fun names(words: List<String>) = chains.any { chain -> chain.dishes.firstOrNull()?.chainWords?.any { it in words } == true }
}

/** Packaged foods and barcodes, from openfoodfacts.org. Needs the internet. Call these off the main thread. */
object OpenFoodFacts {
    class Offline : Exception()
    private const val FIELDS = "code,product_name,brands,nutriments,serving_size,serving_quantity,categories_tags"

    private fun get(url: String): JsonObject? {
        try {
            val link = URL(url).openConnection() as HttpURLConnection
            try {
                link.connectTimeout = 12_000; link.readTimeout = 12_000
                link.setRequestProperty("User-Agent", "Trackr/0.4 (Android; personal app; github.com/Hanson-A)")
                if (link.responseCode == 404) return null
                if (link.responseCode != 200) throw Offline()
                return Json.parseToJsonElement(link.inputStream.use { it.readBytes().decodeToString() }).jsonObject
            } finally { link.disconnect() }
        } catch (e: Exception) { throw Offline() }
    }

    /** Null when nobody has added the product yet. */
    fun product(barcode: String): FoodItem? {
        val digits = barcode.filter { it.isDigit() }
        if (digits.length < 6) return null
        return (get("https://world.openfoodfacts.org/api/v2/product/$digits.json?fields=$FIELDS")?.get("product") as? JsonObject)?.let { food(it, digits) }
    }

    fun search(text: String): List<FoodItem> {
        val q = URLEncoder.encode(text, "UTF-8")
        var hits = runCatching { get("https://search.openfoodfacts.org/search?q=$q&page_size=25&fields=$FIELDS")?.get("hits") as? JsonArray }.getOrNull().orEmpty().toList()
        if (hits.size < 3) {
            // The site's older search finds some that the new one misses.
            try {
                hits = hits + (get("https://world.openfoodfacts.org/cgi/search.pl?search_terms=$q&search_simple=1&action=process&json=1&page_size=25&fields=$FIELDS")?.get("products") as? JsonArray).orEmpty()
            } catch (e: Offline) { if (hits.isEmpty()) throw e }
        }
        return hits.filterIsInstance<JsonObject>().mapNotNull { food(it, it.text("code") ?: newId()) }
            .distinctBy { "${it.name}|${it.brand.orEmpty()}|${it.per100.kcal.toInt()}".lowercase() }
    }

    private fun JsonObject.text(key: String) = (this[key] as? JsonPrimitive)?.contentOrNull
    private fun JsonObject.number(key: String) = text(key)?.replace(",", ".")?.toDoubleOrNull()

    fun food(p: JsonObject, code: String): FoodItem? {
        val name = p.text("product_name")?.trim()?.ifEmpty { null } ?: return null
        val n = p["nutriments"] as? JsonObject ?: return null
        val kcal = n.number("energy-kcal_100g") ?: n.number("energy_100g")?.div(4.184) ?: return null
        if (kcal !in 0.0..950.0) return null
        val brands = p["brands"]
        val raw = (brands as? JsonArray)?.firstOrNull()?.jsonPrimitive?.contentOrNull ?: (brands as? JsonPrimitive)?.contentOrNull?.substringBefore(",")
        // Search results write brands as "xx:cristie".
        val brand = raw?.let { if (it.indexOf(':') == 2) it.drop(3).split("-", " ").joinToString(" ") { w -> w.replaceFirstChar(Char::uppercase) } else it }?.trim()
        val portions = mutableListOf<Portion>()
        val grams = p.number("serving_quantity")
        if (grams != null && grams > 0 && grams < 2000) {
            val size = p.text("serving_size")?.trim()?.ifEmpty { null } ?: "${num(grams)} g"
            portions += Portion(if ("serving" in size.lowercase()) size else "1 serving ($size)", grams)
            portions += measures(size, grams)
        }
        portions += Portion("100 g", 100.0)
        val tags = (p["categories_tags"] as? JsonArray).orEmpty().joinToString(" ") { it.jsonPrimitive.content }
        val kind = if ("beverages" in tags) FoodKind.Drink else if ("snacks" in tags || "desserts" in tags) FoodKind.Snack else FoodKind.Meal
        return FoodItem("off-$code", name, brand, kind,
            Nutrients(kcal, n.number("proteins_100g") ?: 0.0, n.number("carbohydrates_100g") ?: 0.0, n.number("fat_100g") ?: 0.0, n.number("fiber_100g"),
                n.number("sugars_100g"), n.number("saturated-fat_100g"), n.number("sodium_100g")?.times(1000)), portions, FoodSource.OpenFoodFacts)
    }

    /** Reads a label's serving, like "1/4 cup (63 g)" or "2 slices (70 g)", so the food can also be counted in cups or slices. */
    fun measures(size: String, grams: Double): List<Portion> {
        var text = size.lowercase()
        for ((sign, plain) in listOf("¼" to "1/4", "⅓" to "1/3", "½" to "1/2", "⅔" to "2/3", "¾" to "3/4")) text = text.replace(sign, " $plain")
        val units = listOf("cup" to "cups?|tasses?", "tbsp" to "tbsps?|tablespoons?|c\\. à soupe", "tsp" to "tsps?|teaspoons?",
            "slice" to "slices?|tranches?", "piece" to "pieces?|pcs?|morceaux")
        for ((unit, words) in units) {
            val hit = Regex("(\\d+ +)?\\d+([./]\\d+)? *($words)\\b").find(text)?.value ?: continue
            val amount = Regex("[0-9./]+").findAll(hit).sumOf { word ->
                val halves = word.value.split("/").mapNotNull { it.toDoubleOrNull() }
                if (halves.size == 2 && halves[1] > 0) halves[0] / halves[1] else halves.firstOrNull() ?: 0.0
            }
            if (amount <= 0) continue
            // Labels round a third of a cup to 0.33.
            val exact = Amount.parts.firstOrNull { abs(it.first - amount) < 0.006 }?.first ?: amount
            return if (amount == 1.0) emptyList() else listOf(Portion("1 $unit", (grams / exact * 10).roundToInt() / 10.0))
        }
        // Drinks and liquid eggs give millilitres. A Canadian cup is 250.
        return if (Regex("\\d *ml\\b").containsMatchIn(text)) listOf(Portion("1 cup", 250.0)) else emptyList()
    }
}
