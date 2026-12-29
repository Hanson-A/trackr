package com.hanson.trackr

import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.os.Environment
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.BySelector
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiObject2
import androidx.test.uiautomator.Until
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.time.LocalDateTime

/** Uses the app the way a person would, with sample data, and takes pictures on the way. */
@RunWith(AndroidJUnit4::class)
class TapsTest {
    private val tools = InstrumentationRegistry.getInstrumentation()
    private val phone = UiDevice.getInstance(tools)
    private val app = tools.targetContext
    // The food icons never stop floating, so don't wait for the screen to be still.
    init { androidx.test.uiautomator.Configurator.getInstance().waitForIdleTimeout = 600 }

    private fun open(look: String?, vararg extra: Pair<String, String>) {
        tools.runOnMainSync { if (look != null) Store.show(Demo.data(look)) }
        val intent = Intent(app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        if (look != null) intent.putExtra("demo", look)
        extra.forEach { intent.putExtra(it.first, it.second) }
        app.startActivity(intent)
        phone.wait(Until.hasObject(By.pkg("com.hanson.trackr").depth(0)), 8000)
        Thread.sleep(3800)
    }

    private fun shot(name: String) { phone.takeScreenshot(File(app.getExternalFilesDir(null), "$name.png")) }
    /** The test tool keeps old labels around while something on screen is always moving, so it's told to look again. */
    private fun fresh() { if (Build.VERSION.SDK_INT >= 34) tools.uiAutomation.clearCache() }
    private fun find(what: BySelector): UiObject2 {
        repeat(8) { fresh(); phone.findObject(what)?.let { return it }; Thread.sleep(500) }
        shot("not-found"); throw AssertionError("not on screen: $what")
    }
    private fun tap(what: BySelector) { find(what).click(); Thread.sleep(900) }
    private fun type(field: String, text: String) { tap(By.desc(field)); phone.executeShellCommand("input text ${text.replace(" ", "%s")}"); Thread.sleep(900) }
    private fun hideKeyboard() { if ("mInputShown=true" in phone.executeShellCommand("dumpsys input_method")) { phone.pressBack(); Thread.sleep(500) } }
    private fun reach(what: BySelector): UiObject2 {
        val w = phone.displayWidth; val h = phone.displayHeight
        repeat(9) {
            fresh()
            // Clear of the nav bar and the phone's own gesture strip.
            phone.findObject(what)?.let { if (it.visibleCenter.y < h * 0.86) return it }
            phone.swipe(w / 2, h * 7 / 10, w / 2, h * 4 / 10, 25)
            Thread.sleep(700)
        }
        phone.findObject(what)?.let { return it }
        shot("cant-reach")
        throw AssertionError("can't reach $what")
    }

    @Test fun a_looks() {
        for (look in listOf("lemon-light", "lemon-dark", "plain-light", "plain-dark", "gray-light", "gray-dark", "cobalt-dark", "ember-light")) {
            open(look); shot("today-$look")
            tap(By.text("Nutrition")); shot("nutrition-$look")
        }
        open("gray-dark"); tap(By.text("You")); shot("you-1")
        reach(By.text("Erase everything")); shot("you-2")
    }

    @Test fun b_tasksAndRoutines() {
        open("plain-light")
        tap(By.desc("Mark Laundry done")); shot("ticked")
        assertTrue(Store.data.rows(Store.date).first { it.title == "Laundry" }.isDone)
        tap(By.desc("Routines")); shot("routines")
        tap(By.textStartsWith("Evening")); shot("routine-edit")
        type("Add a task", "Pack a bag"); phone.pressEnter(); Thread.sleep(600); shot("routine-typed"); hideKeyboard()
        reach(By.text("Save")).click(); Thread.sleep(1200)
        reach(By.text("Done")).click(); Thread.sleep(1200)
        reach(By.text("Pack a bag"))
        open("plain-light", "open" to "plan"); shot("plan")
        type("Add a task for today", "Buy stamps"); phone.pressEnter(); Thread.sleep(600); shot("plan-typed"); hideKeyboard()
        tap(By.text("Get groceries")); find(By.desc("Remove Get groceries"))
        reach(By.desc("Do Call the bank today")).click(); Thread.sleep(700); shot("plan-after")
        tap(By.desc("Close")); reach(By.text("Buy stamps")); reach(By.text("Call the bank")); shot("today-planned")
    }

    @Test fun c_newTask() {
        open("lemon-light")
        tap(By.desc("Add")); shot("task-new")
        type("Name", "Stretch"); shot("task-keyboard"); hideKeyboard()
        tap(By.descStartsWith("Repeats")); shot("task-repeats")
        tap(By.text("Morning, Every day"))
        tap(By.desc("Set a time")); tap(By.descStartsWith("Time, ")); shot("task-time")
        tap(By.text("Set")); shot("task-filled")
        reach(By.text("Add task")).click(); Thread.sleep(1300)
        reach(By.text("Stretch")); shot("task-added")
        tap(By.desc("Add")); tap(By.descStartsWith("Day, ")); shot("task-day")
    }

    @Test fun d_medicineAndWater() {
        open("lemon-light"); tap(By.text("Nutrition"))
        reach(By.descStartsWith("Not taken yet")).click(); Thread.sleep(900); shot("taken")
        assertTrue(Store.data.doses(Store.date).all { it.isDone }); find(By.descStartsWith("Taken, 11"))
        tap(By.descStartsWith("Medicine at 8")); shot("medicine-info"); phone.click(phone.displayWidth / 2, phone.displayHeight * 7 / 10)
        assertTrue(phone.wait(Until.gone(By.text("1 capsule")), 3000)); Thread.sleep(600)
        reach(By.desc("2 L, empty")).click(); Thread.sleep(900); shot("water-tapped"); assertTrue(Store.data.cups(Store.today) == 8); find(By.desc("2 L, full")); shot("water-full")
        tap(By.desc("Add")); tap(By.text("Medicine")); shot("medicine-new")
    }

    @Test fun e_welcome() {
        tools.runOnMainSync { Store.show(AppData()) }
        open(null); shot("welcome")
        type("Your name (optional)", "Hanson"); hideKeyboard()
        tap(By.text("Gray"))
        reach(By.text("Start")); shot("welcome-2"); find(By.text("Start")).click(); Thread.sleep(1500)
        if (Build.VERSION.SDK_INT >= 33) phone.findObject(By.text("Allow"))?.click()
        Thread.sleep(800); find(By.text("Nothing here yet")); shot("welcome-done")
        assertTrue(Store.data.settings.name == "Hanson" && Store.data.settings.theme == ThemeID.Gray)
    }

    /** A real alarm, a minute from now, with the app closed to the Home Screen. */
    @Test fun f_reminders() {
        phone.executeShellCommand("pm grant com.hanson.trackr android.permission.POST_NOTIFICATIONS")
        open("lemon-light")
        val soon = LocalDateTime.now().plusSeconds(75)
        tools.runOnMainSync { Store.settings { copy(planAt = soon.hour * 60 + soon.minute) } }
        Thread.sleep(1500)
        phone.pressHome()
        val manager = app.getSystemService(NotificationManager::class.java)
        var got: String? = null
        for (i in 0 until 60) {
            got = manager.activeNotifications.firstOrNull { it.tag.orEmpty().startsWith("plan-") }?.notification?.extras?.getString("android.title")
            if (got != null) break
            Thread.sleep(2000)
        }
        assertTrue("the reminder should show, got $got", got == "Plan your day")
        phone.openNotification(); Thread.sleep(1500); shot("notification")
        tap(By.text("Plan your day")); Thread.sleep(3500); shot("from-notification")
        find(By.desc("Add a task for today"))
    }

    @Test fun g_splashPlaysOnce() {
        open("gray-dark"); phone.pressHome(); Thread.sleep(1000)
        app.startActivity(app.packageManager.getLaunchIntentForPackage(app.packageName)!!)
        Thread.sleep(600); shot("back")
        assertNotNull(phone.findObject(By.text("Today")))
        assertNull(phone.findObject(By.text("Welcome to Trackr.")))
    }

    private fun search(text: String) { type("Search foods", text); hideKeyboard(); Thread.sleep(900) }

    @Test fun h_food() {
        open("lemon-light"); tap(By.text("Nutrition")); shot("nutrition")
        tap(By.desc("Add")); Thread.sleep(1500); shot("food-home")
        search("egg white"); shot("food-search"); tap(By.text("Egg white")); shot("portion")
        tap(By.descStartsWith("Portion, ")); shot("portion-menu"); tap(By.text("1 cup"))
        tap(By.desc("Amount")); phone.executeShellCommand("input text 3"); Thread.sleep(700); hideKeyboard()
        tap(By.desc("And \u2153")); shot("portion-cups"); find(By.text("421"))
        reach(By.text("Add")).click(); Thread.sleep(1300); shot("food-added"); tap(By.text("Done, 1 added")); Thread.sleep(900)
        assertTrue(Store.data.foods(Store.today).any { it.name == "Egg white" && it.calories == 421 })
        tap(By.desc("Add")); Thread.sleep(700); tap(By.text("Fast food")); shot("chains"); tap(By.text("McDonald's")); shot("menu")
        tap(By.desc("Add Big Mac")); tap(By.text("Done, 1 added")); assertTrue(Store.data.foods(Store.today).any { it.name == "Big Mac" })
    }

    @Test fun j_mealsAndGoals() {
        open("lemon-light"); tap(By.text("Nutrition")); tap(By.desc("Add")); Thread.sleep(1500)
        tap(By.text("Build meal")); shot("meal-empty"); tap(By.text("Add food")); search("white bread"); tap(By.desc("Add White bread")); tap(By.text("Done, 1 added")); shot("meal-built")
        reach(By.textStartsWith("Add meal, ")).click(); Thread.sleep(1300)
        tap(By.text("Quick add")); type("What did you have?", "Soup"); hideKeyboard(); tap(By.desc("Calories")); phone.executeShellCommand("input text 210"); Thread.sleep(700); hideKeyboard(); shot("quick")
        reach(By.text("Add food")).click(); Thread.sleep(1300); assertTrue(Store.data.foods(Store.today).any { it.name == "Soup" && it.calories == 210 })
        tap(By.desc("Close")); shot("nutrition-full"); reach(By.text("Work out my goals")); shot("diary"); tap(By.text("Work out my goals")); shot("goals")
    }

    /** Needs the internet: a real barcode and a brand search. */
    @Test fun k_online() {
        open("lemon-light"); tap(By.text("Nutrition")); tap(By.desc("Add")); Thread.sleep(1500)
        tap(By.text("Scan")); shot("scan"); type("Barcode number", "3017620422003"); hideKeyboard(); tap(By.text("Look it up")); Thread.sleep(6000); shot("barcode")
        find(By.textContains("Nutella")); reach(By.text("Add")).click(); Thread.sleep(1500)
        assertTrue(Store.data.foods(Store.today).any { "Nutella" in it.name })
        search("oreo"); reach(By.text("Search brands online")).click(); Thread.sleep(9000); shot("brands")
    }

    /** Plans food for tomorrow and today, then ticks, unticks, replaces and removes it. */
    @Test fun i_plan() {
        open("plain-light"); tap(By.text("Nutrition"))
        tap(By.desc("Add")); Thread.sleep(1500); tap(By.text("Plan")); shot("plan-empty")
        val today = Store.today; val tomorrow = Day.add(1, today); val eaten = Store.data.foods(today).total().kcal
        tap(By.text("Lunch")); search("white bread"); tap(By.desc("Add White bread")); assertTrue(Store.data.planned(tomorrow).single().slot == Meal.Lunch)
        tap(By.text("1 planned")); shot("plan-tomorrow")
        tap(By.desc("Today")); tap(By.desc("Add White bread")); tap(By.desc("Clear search")); search("egg white"); tap(By.desc("Add Egg white")); tap(By.text("Done, 2 planned"))
        Thread.sleep(700); shot("plan-ring")
        assertTrue("planned food isn't counted", Store.data.foods(today).total().kcal == eaten && Store.data.planned(today).size == 2)
        reach(By.desc("Not eaten yet, White bread")); shot("plan-diary")
        tap(By.desc("Not eaten yet, White bread")); shot("plan-ticked"); assertTrue(Store.data.foods(today).any { it.name == "White bread" })
        reach(By.desc("Ate White bread")).click(); Thread.sleep(900); assertTrue(Store.data.planned(today).size == 2); reach(By.desc("Not eaten yet, White bread")).click(); Thread.sleep(900)
        reach(By.desc("Options for Egg white")).click(); Thread.sleep(900); shot("plan-options"); tap(By.text("Replace")); Thread.sleep(600)
        search("banana"); shot("plan-replace"); tap(By.descStartsWith("Add Banana")); Thread.sleep(900); shot("plan-replaced")
        assertTrue(Store.data.planned(today).isEmpty() && Store.data.foods(today).any { it.name.startsWith("Banana") })
        repeat(3) { phone.swipe(540, 800, 540, 1900, 12); Thread.sleep(500) }
        tap(By.desc("Day after")); shot("plan-ahead"); reach(By.desc("Options for White bread")).click(); Thread.sleep(700); tap(By.text("Remove"))
        assertTrue(Store.data.plannedFoods.isEmpty())
        open("gray-dark"); tap(By.text("Nutrition")); tap(By.desc("Add")); Thread.sleep(900); tap(By.text("Plan")); tap(By.desc("Add Apple")); tap(By.text("1 planned")); shot("plan-dark")
    }

    /** Holds a pill to change it, uses the list on the add page, then deletes it. */
    @Test fun m_medicine() {
        phone.executeShellCommand("pm grant com.hanson.trackr android.permission.POST_NOTIFICATIONS")
        open("lemon-light"); tap(By.text("Nutrition"))
        val pill = reach(By.desc("Medicine at 8:05 AM")).visibleCenter
        phone.swipe(pill.x, pill.y, pill.x, pill.y, 220); Thread.sleep(900); shot("med-hold")
        tap(By.text("Edit dose and times")); Thread.sleep(900); shot("med-edit"); type("Dose", "x"); hideKeyboard()
        tap(By.desc("Remove time 2")); reach(By.text("Save")).click(); Thread.sleep(1500)
        val one = Store.data.medicines.single(); assertTrue("changed: $one", one.times == listOf(485) && "x" in one.dose)
        assertTrue(Store.data.doses(Store.date).single().isDone)
        tap(By.desc("Add")); tap(By.text("Medicine")); shot("med-list")
        tap(By.desc("Options for Medicine name")); shot("med-options"); tap(By.text("Edit")); Thread.sleep(700); find(By.text("Edit medicine")); tap(By.desc("Close"))
        tap(By.desc("Options for Medicine name")); tap(By.text("Delete")); shot("med-delete"); tap(By.text("Delete"))
        assertTrue(Store.data.medicines.isEmpty()); shot("med-empty")
    }

    /** The pictures in the guide for friends. */
    @Test fun l_guide() {
        phone.executeShellCommand("settings put global sysui_demo_allowed 1")
        for (it in listOf("enter", "clock -e hhmm 0941", "network -e wifi show -e level 4 -e fully true -e mobile hide", "battery -e level 100 -e plugged false", "notifications -e visible false"))
            phone.executeShellCommand("am broadcast -a com.android.systemui.demo -e command $it")
        open("lemon-light-guide"); shot("g-today")
        tap(By.desc("Routines")); shot("g-routines"); tap(By.desc("Close"))
        tap(By.desc("Plan your day")); shot("g-plan-day"); tap(By.desc("Close"))
        tap(By.text("Nutrition")); Thread.sleep(1200); shot("g-nutrition")
        reach(By.text("Work out my goals")); shot("g-diary")
        tap(By.desc("Add")); Thread.sleep(1500); tap(By.text("Lunch")); search("chicken"); shot("g-search"); tap(By.desc("Clear search")); hideKeyboard()
        tap(By.text("Fast food")); tap(By.text("Tim Hortons")); shot("g-menu"); tap(By.desc("Close"))
        tap(By.text("Plan")); tap(By.text("3 planned")); shot("g-plan")
        open("lemon-light-guide"); tap(By.text("You")); reach(By.text("Gray")); shot("g-themes")
        open("gray-dark-guide"); shot("g-dark"); open("cobalt-dark-guide"); tap(By.text("Nutrition")); Thread.sleep(1200); shot("g-dark-food")
        phone.executeShellCommand("am broadcast -a com.android.systemui.demo -e command exit")
    }
}
