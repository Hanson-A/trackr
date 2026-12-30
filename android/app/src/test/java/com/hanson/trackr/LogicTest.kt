package com.hanson.trackr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class LogicTest {
    private val monday = LocalDate.of(2026, 12, 28)
    private val tuesday = monday.plusDays(1)
    private val key = Day.key(monday)
    private val morning = DayRoutine("R1", "Morning")
    private val gym = DayRoutine("R2", "Gym", setOf(2, 4))
    private val data = AppData(
        items = listOf(
            PlanItem("A", "Make the bed", day = key, minutes = 420, remind = true, routine = "R1"),
            PlanItem("B", "Stretch", day = key, routine = "R2"),
            PlanItem("C", "Call the bank", day = key, minutes = 600, remind = true, priority = 3),
        ),
        dayRoutines = listOf(morning, gym),
        medicines = listOf(Medicine("M", "Pill", "1", listOf(480, 1320))),
    )

    @Test fun routinesComeBackAndExtrasDoNot() {
        assertEquals(listOf("Make the bed", "Pill", "Call the bank", "Pill", "Stretch"), data.rows(monday).map { it.title })
        assertEquals(listOf("Make the bed", "Pill", "Pill"), data.rows(tuesday).map { it.title })
        assertEquals(listOf("Call the bank"), data.unfinished(Day.key(tuesday)).map { it.title })
        val done = data.toggle(data.rows(monday).first { it.id == "C" }, key)
        assertTrue(done.unfinished(Day.key(tuesday)).isEmpty())
        assertTrue(done.rows(monday).first { it.id == "C" }.isDone)
        assertFalse(done.toggle(done.rows(monday).first { it.id == "C" }, key).rows(monday).any { it.isDone })
    }

    @Test fun remembersTasks() {
        var d = AppData().plan("Get groceries", key).plan(" get groceries ", key).plan("Green tea", key)
        assertEquals(2, d.knownTasks.size)
        assertEquals("get groceries", d.suggestions("").first().key)
        assertEquals(listOf("Green tea", "get groceries"), d.suggestions("gr").map { it.title })
        d = d.save(d.items.first().copy(minutes = 600, note = "milk")).remember(PlanItem(title = "Get groceries", note = "milk", minutes = 600))
        assertEquals(600, d.plan("get groceries", key).items.last().minutes)
        assertTrue(d.suggestions("", listOf("Green tea", "GET groceries")).isEmpty())
    }

    @Test fun savingARoutine() {
        val d = data.save(morning.copy(name = "Early"), listOf(PlanItem("Z", "Read")))
        assertEquals(listOf("Read"), d.tasksIn("R1").map { it.title })
        assertEquals("Early", d.rows(tuesday).first { it.id == "Z" }.routine)
        assertEquals(listOf("C", "B"), d.deleteRoutine("R1").rows(monday).filter { it.source is DayRow.Source.Item }.map { it.id })
    }

    @Test fun water() {
        assertEquals("1.25 L", Water.text(1250.0)); assertEquals("2.5 / 2 L", Water.progress(2500.0, 2000.0)); assertEquals("0 / 2 L", Water.progress(0.0, 2000.0))
        val d = data.drink(500.0, key, 1.0).drink(330.0, key, null)
        assertEquals(830.0, d.water(key), 0.0)
        assertEquals(330.0, d.unDrink(d.waterLog.getValue(key).first().id, key).water(key), 0.0)
    }

    /** Files from before 0.4 kept water as drops out of eight. */
    @Test fun oldDropsBecomeAmounts() {
        val old = AppData(water = mapOf("2026-12-28" to 3, "2026-12-27" to 8), waterDrop = mapOf("2026-12-27" to 300.0), settings = AppSettings(waterMl = 2400)).upToDate("2026-12-28")
        assertEquals(900.0, old.water("2026-12-28"), 0.0); assertEquals(2400.0, old.water("2026-12-27"), 0.0)
        assertTrue(old.water.isEmpty()); assertEquals(old, old.upToDate("2026-12-28"))
    }

    @Test fun laterMovesAnHour() {
        val row = data.rows(monday).first { it.id == "C" }
        assertEquals(660, data.later(row, key, 500).rows(monday).first { it.id == "C" }.minutes)
        assertEquals(1435, data.later(row, key, 1430).rows(monday).first { it.id == "C" }.minutes)
    }

    @Test fun reminders() {
        assertEquals(listOf(300, 420, 480, 600, 1320), data.reminders(monday).map { it.at.hour * 60 + it.at.minute })
        assertEquals("2 tasks from your routines today. Anything to add?", data.planText(monday))
        assertEquals("1 task from your routines today. Anything to add?", data.planText(tuesday))
        assertEquals("Make the bed", data.upcoming(monday.atTime(5, 0), 1).firstOrNull()?.title)
        assertEquals(tuesday.atTime(5, 0), data.upcoming(monday.atTime(23, 0), 1).firstOrNull()?.at)
        val done = data.toggle(data.rows(monday).first(), key)
        assertEquals("Time for your medicine", done.upcoming(monday.atTime(5, 0), 1).firstOrNull()?.title)
        assertEquals(null, AppData(settings = AppSettings(planReminder = false)).upcoming(monday.atTime(5, 0), 1).firstOrNull())
    }

    /** Early ones move back, even over midnight, and every one is set at once so a late one can't hold up the next. */
    @Test fun earlyReminders() {
        val d = AppData(settings = AppSettings(planReminder = false), medicines = listOf(Medicine(id = "M", name = "x", times = listOf(3, 600), nudge = Nudge(5, true))),
            items = listOf(PlanItem(id = "T", title = "Class", day = "2026-12-28", minutes = 610, remind = true, nudge = Nudge(10))))
        val day = LocalDate.parse("2026-12-28")
        val all = d.reminders(day)
        assertEquals(listOf(day.minusDays(1).atTime(23, 58), day.atTime(9, 55), day.atTime(10, 0)), all.map { it.at })
        assertEquals(listOf(true, true, false), all.map { it.alarm }); assertEquals("In 10 minutes.", all.last().text)
        assertEquals(5, d.upcoming(day.minusDays(1).atTime(12, 0), 5).size)
    }

    /** Tasks from before 0.5 start reminding, but only the ones still to come. */
    @Test fun oldTasksRemind() {
        val d = AppData(items = listOf(PlanItem(id = "a", day = "2026-12-01", minutes = 60), PlanItem(id = "b", day = "2026-12-31", minutes = 60), PlanItem(id = "c", day = "2026-12-31"), PlanItem(id = "d", day = "2026-01-01", minutes = 60, routine = "r"))).remindTimed("2026-12-30")
        assertEquals(listOf("b", "d"), d.items.filter { it.remind }.map { it.id })
    }

    @Test fun changingAMedicine() {
        val taken = data.toggle(data.doses(monday).first(), key)
        val moved = taken.save(Medicine("M", "Pill", "2", listOf(500, 1320)), key)
        assertEquals(listOf(500, 1320), moved.doses(monday).map { it.minutes })
        assertEquals("taken stays taken when the time moves", listOf(true, false), moved.doses(monday).map { it.isDone })
        assertEquals(listOf(true), taken.save(Medicine("M", "Pill", "1", listOf(480)), key).doses(monday).map { it.isDone })
        assertTrue(taken.deleteMedicine("M").doses(monday).isEmpty())
    }

    @Test fun weekdays() {
        assertEquals(1, Day.weekday(LocalDate.of(2026, 12, 27)))
        assertEquals("Weekdays", Day.list(setOf(2, 3, 4, 5, 6))); assertEquals("Mon, Wed", Day.list(setOf(4, 2)))
    }
}

class FileTest {
    @Test fun savesAndReadsBack() {
        val d = AppData(medicines = listOf(Medicine(name = "Pill")), settings = AppSettings(theme = ThemeID.Gray).with(Shade.Dark))
            .plan("Task", "2026-12-28").drink(750.0, "2026-12-28", 5.0)
        assertEquals(d, json.decodeFromString<AppData>(json.encodeToString(d)))
    }

    @Test fun readsAnIphoneBackup() {
        val text = """{"items":[{"id":"A1","title":"Old","note":"","isRoutine":false,"weekdays":[],"day":"2026-12-28","remind":true,"minutes":600,"priority":3,"routine":"R1"}],
            "dayRoutines":[{"id":"R1","name":"Morning","weekdays":[2,3]}],"foods":[{"name":"x"}],"done":{"2026-12-28":{"A1":820000000.5}},
            "medicines":[],"moved":{},"water":{"2026-12-28":3},"settings":{"name":"Hanson","theme":"plain","dark":true,"matchPhone":false,"calorieGoal":2200,"waterMl":2400}}"""
        val d = json.decodeFromString<AppData>(text)
        assertEquals(ThemeID.Plain, d.settings.theme); assertEquals(Shade.Dark, d.settings.shade)
        assertTrue(d.rows(LocalDate.of(2026, 12, 28)).single().isDone)
        assertEquals(900.0, d.upToDate("2026-12-28").water("2026-12-28"), 0.0)
    }
}
