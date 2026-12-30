package com.hanson.trackr

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File

class FoodTest {
    private val today = "2026-12-29"
    private val tomorrow = "2026-12-30"
    private fun food(name: String, kcal: Double, day: String = today) =
        FoodEntry.of(FoodItem(name, name, per100 = Nutrients(kcal, 10.0), portions = listOf(Portion("1 cup", 200.0))), meal = Meal.Lunch, day = day)

    @Before fun load() {
        FoodList.load(File("src/main/assets/foods.json").readText())
        FastFood.load(File("src/main/assets/fastfood.json").readText())
    }

    @Test fun planningAhead() {
        val rice = food("Rice", 130.0, tomorrow); val egg = food("Egg", 50.0, tomorrow)
        var d = AppData().log(rice, today).log(egg, today)
        assertEquals("food for tomorrow goes in the plan", 2, d.plannedFoods.size)
        assertTrue(d.foods.isEmpty() && d.recentFoods().isEmpty())
        // The next day: tick one, take it back, tick again.
        d = d.eat(setOf(rice.id))
        assertEquals(260.0, d.foods(tomorrow).total().kcal, 0.001); assertEquals(listOf("Egg"), d.planned(tomorrow).map { it.name })
        assertEquals(2, d.uneat(rice.id).plannedFoods.size); assertTrue(d.uneat(rice.id).foods.isEmpty())
        // Changing the amount keeps the tick.
        d = d.log(FoodEntry.of(rice.food!!, amount = 2.0, meal = Meal.Lunch, day = tomorrow).copy(id = rice.id), tomorrow)
        assertEquals(true, d.foods.single().fromPlan); assertEquals(520, d.foods.single().calories)
        // Had something else instead of the egg.
        d = d.swap(egg, food("Toast", 70.0, today), tomorrow)
        assertTrue(d.plannedFoods.isEmpty()); assertEquals(listOf("Rice", "Toast"), d.foods(tomorrow).map { it.name })
        assertEquals(1, d.copyFood(listOf(d.foods[0]), "2026-12-31", tomorrow).planned("2026-12-31").size)
        assertEquals(d, json.decodeFromString<AppData>(json.encodeToString(d)))
    }

    @Test fun mealsAndAmounts() {
        assertEquals("3⅓ cups", Portion("1 cup", 1.0).text(3 + 1.0 / 3)); assertEquals("½ cup", Portion("1 cup", 1.0).text(0.5))
        assertEquals("2 x large egg", Portion("1 large egg", 1.0).text(2.0)); assertEquals("150 g", Portion.GRAM.text(150.0))
        val d = AppData(foods = listOf(food("Rice", 130.0), food("Egg", 50.0)))
        val one = d.combine(d.foods, Meal.Lunch, today)
        assertEquals("Rice and egg", one.foods.single().name); assertEquals(360, one.foods.single().calories)
        assertEquals(listOf("Rice", "Egg"), one.split(one.foods.single().id).foods.map { it.name })
        val saved = SavedMeal(name = "Bowl", items = d.foods)
        val opened = AppData(savedMeals = listOf(saved)).opened(FoodEntry.of(saved.food, amount = 2.0, meal = Meal.Dinner, day = today))
        assertEquals(720, opened.calories); assertEquals(2, opened.items!!.size)
        assertEquals(180, SavedMeal(servings = 2.0, items = d.foods).food.usualCalories)
    }

    @Test fun finding() {
        assertTrue(FoodList.rows.size > 1000)
        for (food in listOf("egg white", "white bread", "banana", "Almond milk")) assertTrue(food, FoodList.search(food).first().name.lowercase().startsWith(food.lowercase()))
        assertEquals("Big Mac", FastFood.search("big mac").first().name)
        assertEquals("Big Mac", FastFood.search("mcdonalds big mac").first().name)
        assertEquals(6, FastFood.chains.size)
        assertTrue(FastFood.search("dq blizzard").isNotEmpty())
    }

    @Test fun labels() {
        assertEquals(listOf(Portion("1 cup", 252.0)), OpenFoodFacts.measures("1/4 cup (63 g)", 63.0))
        assertEquals(listOf(Portion("1 slice", 35.0)), OpenFoodFacts.measures("2 slices (70 g)", 70.0))
        val p = Json.parseToJsonElement("""{"product_name":"Spread","brands":"Nutella, Ferrero","nutriments":{"energy-kcal_100g":539,"proteins_100g":"6.3","fat_100g":30.9,"carbohydrates_100g":57.5,"sodium_100g":0.0428},"serving_size":"15 g","serving_quantity":"15","categories_tags":["en:snacks"]}""")
        val item = OpenFoodFacts.food(p.jsonObject, "1")!!
        assertEquals("Nutella", item.brand); assertEquals(81, item.usualCalories); assertEquals(FoodKind.Snack, item.kind); assertEquals(42.8, item.per100.sodium!!, 0.01)
    }

    @Test fun goals() {
        val g = BodyInfo(age = 20, cm = 175.0).goals(75.0)
        assertEquals(2400, g.calories); assertEquals(120, g.protein)
    }

    @Test fun readsIphoneFoods() {
        val text = """{"items":[],"settings":{},"foods":[{"id":"A","day":"2026-12-29","name":"Rice","kind":"fastFood","calories":260,"protein":5,"carbs":56,"fat":1,"meal":"dinner",
            "full":{"kcal":260.4,"protein":5,"carbs":56,"fat":1},"portion":{"label":"1 cup","grams":200},"amount":1,"fromPlan":true,"food":{"id":"usda-1","name":"Rice","kind":"meal","per100":{"kcal":130.2,"protein":2.5,"carbs":28,"fat":0.5},"portions":[],"source":"openFoodFacts"}}],
            "plannedFoods":[{"id":"B","day":"2026-12-30","name":"Egg","kind":"meal","calories":70,"protein":6,"carbs":0,"fat":5}]}"""
        val d = json.decodeFromString<AppData>(text)
        assertEquals(FoodKind.FastFood, d.foods[0].kind); assertEquals(Meal.Dinner, d.foods[0].slot); assertEquals(FoodSource.OpenFoodFacts, d.foods[0].food!!.source)
        assertEquals("Egg", d.planned("2026-12-30").single().name)
    }

    @Test fun plansRepeat() {
        fun food(name: String) = FoodEntry(name = name, day = "", meal = Meal.Lunch, amount = "1", nutrients = Nutrients(100.0))
        val plan = FoodPlan(id = "P", start = "2027-01-04", weeks = 4, first = listOf(FoodPlan.Item(entry = food("Oats")), FoodPlan.Item(weekday = 2, entry = food("Eggs"))), second = listOf(FoodPlan.Item(entry = food("Rice"))))
        assertEquals("2027-01-31", plan.end)
        var d = AppData().save(plan, "2027-01-01")
        assertEquals(30, d.plannedFoods.size)
        assertEquals(listOf("Oats", "Eggs"), d.planned("2027-01-04").map { it.name }); assertEquals(listOf("Rice"), d.planned("2027-01-11").map { it.name }); assertEquals(listOf("Oats"), d.planned("2027-01-19").map { it.name })
        d = d.removeFood(d.planned("2027-01-05").single().id); assertTrue(d.planned("2027-01-05").isEmpty()); assertEquals(plan, d.foodPlans.single())
        d = d.save(plan.copy(second = null), "2027-01-06")
        assertTrue(d.planned("2027-01-05").isEmpty()); assertEquals(listOf("Oats", "Eggs"), d.planned("2027-01-11").map { it.name })
        d = d.deletePlan("P", "2027-01-06"); assertEquals(2, d.plannedFoods.size); assertTrue(d.foodPlans.isEmpty())
    }

    @Test fun paceAndGoals() {
        val info = BodyInfo(BodyInfo.Sex.Male, 20, 178.0, BodyInfo.Activity.Active)
        val keep = info.copy(pace = 0.0).goals(80.0).calories
        assertEquals(keep - 1000, info.copy(pace = -2.0).goals(80.0).calories); assertEquals(-2.0, info.copy(pace = -9.0).weekly, 0.0)
        assertEquals(-1.0, info.copy(aim = BodyInfo.Aim.Lose).weekly, 0.0)
        assertEquals("Lose 1.5 lb a week", paceText(-1.5, false)); assertEquals("Lose 0.9 kg a week", paceText(-0.9 * BodyInfo.POUNDS_IN_KG, true))
        val own = AppSettings(calorieGoal = 2200, proteinGoal = 150).fitted()
        assertEquals(150, own.proteinGoal); assertTrue(kotlin.math.abs(own.proteinGoal * 4 + own.carbsGoal * 4 + own.fatGoal * 9 - 2200) <= 5)
    }

    @Test fun iconsFollowTheName() {
        assertEquals("cookie", FoodIcons.guess("Chocolate chip cookie", FoodKind.Snack, null)); assertEquals("coffee", FoodIcons.guess("Coffee, brewed", FoodKind.Drink, null))
        assertEquals("bowl", FoodIcons.guess("Zzz", FoodKind.Meal, null))
    }
}
