package com.hanson.trackr

/** Sample data for the tests and pictures. The app you install never shows it. */
object Demo {
    /** "plain-dark", "lemon-light", or "ember-phone" to follow the phone. */
    fun data(look: String): AppData {
        val today = Store.today
        val (name, shade) = look.split("-")
        val guide = look.endsWith("-guide")
        val morning = DayRoutine(name = "Morning")
        val evening = DayRoutine(name = "Evening")
        val med = Medicine(name = "Medicine name", dose = "1 capsule", times = listOf(485, 1438))
        val items = listOf(
            PlanItem(title = "Make the bed", day = today, minutes = 1, routine = morning.id),
            PlanItem(title = "Reply to emails", day = today, minutes = 2),
            PlanItem(title = "Finish the lab report", day = today, minutes = 1436, priority = 3),
            PlanItem(title = "Book the dentist", day = today, priority = 2),
            PlanItem(title = "Study session", note = "Chapter 4 notes, 45 min", day = today, minutes = 1430, priority = 3),
            PlanItem(title = "Laundry", day = today, minutes = 1433, routine = evening.id),
            PlanItem(title = "Read 20 pages", day = today, minutes = 1439, routine = evening.id),
            PlanItem(title = "Call the bank", day = Day.add(-1, today)),
        )
        var d = AppData(
            items = items, dayRoutines = listOf(morning, evening, DayRoutine(name = "Clean up", weekdays = setOf(1, 4))), medicines = listOf(med),
            done = mapOf(today to listOf(items[0].id, items[1].id, "${med.id}-485").associateWith { Moment.now() }),
            waterLog = mapOf(today to listOf(Sip(ml = 500.0, at = Moment.now() - 9000), Sip(ml = 750.0, at = Moment.now() - 3000))),
            foods = listOf(
                FoodEntry(day = today, name = "Tea", kind = FoodKind.Drink, calories = 30, carbs = 7, meal = Meal.Breakfast),
                FoodEntry(day = today, name = "Burger and drink", kind = FoodKind.FastFood, calories = 760, protein = 48, carbs = 80, fat = 27, meal = Meal.Lunch),
                FoodEntry(day = today, name = "Yogurt", kind = FoodKind.Snack, calories = 385, protein = 40, carbs = 30, fat = 12, meal = Meal.Breakfast),
                FoodEntry(day = today, name = "Apple", kind = FoodKind.Fruit, calories = 95, carbs = 25, meal = Meal.Snacks),
            ),
            settings = AppSettings(name = "Sam", theme = ThemeID.entries.first { it.name.equals(name, true) }, welcomed = true)
                .with(Shade.entries.first { it.name.equals(shade, true) }),
        )
        for (item in items + PlanItem(title = "Water the plants", day = today) + PlanItem(title = "Get groceries", day = today, minutes = 1080)) d = d.remember(item)
        d = d.remember(PlanItem(title = "Get groceries", day = today, minutes = 1080))
        if (!guide) return d
        // Friendlier sample names for the pictures in the guide.
        val next = Day.add(1, today)
        fun food(name: String, kind: FoodKind, kcal: Int, protein: Int, carbs: Int, fat: Int, meal: Meal, day: String = today) =
            FoodEntry(day = day, name = name, kind = kind, calories = kcal, protein = protein, carbs = carbs, fat = fat, meal = meal)
        return d.copy(
            medicines = listOf(med.copy(name = "Vitamin D", dose = "1 tablet")),
            foods = listOf(food("Oatmeal with berries", FoodKind.Meal, 320, 11, 54, 7, Meal.Breakfast), food("Orange juice", FoodKind.Drink, 110, 2, 26, 0, Meal.Breakfast),
                food("Chicken wrap", FoodKind.FastFood, 480, 34, 46, 17, Meal.Lunch).copy(fromPlan = true), food("Apple", FoodKind.Fruit, 95, 0, 25, 0, Meal.Snacks)),
            plannedFoods = listOf(food("Salmon and rice", FoodKind.Meal, 610, 42, 58, 22, Meal.Dinner), food("Greek yogurt", FoodKind.Snack, 150, 15, 12, 4, Meal.Snacks),
                food("Eggs and toast", FoodKind.Meal, 340, 19, 30, 16, Meal.Breakfast, next), food("Turkey sandwich", FoodKind.Meal, 430, 29, 48, 13, Meal.Lunch, next),
                food("Pasta with chicken", FoodKind.Meal, 640, 41, 78, 17, Meal.Dinner, next)),
        )
    }
}
