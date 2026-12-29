package com.hanson.trackr

/** Sample data for the tests and pictures. The app you install never shows it. */
object Demo {
    /** "plain-dark", "lemon-light", or "ember-phone" to follow the phone. */
    fun data(look: String): AppData {
        val today = Store.today
        val (name, shade) = look.split("-")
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
            water = mapOf(today to 5),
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
        return d.remember(PlanItem(title = "Get groceries", day = today, minutes = 1080))
    }
}
