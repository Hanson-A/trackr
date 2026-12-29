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
    private fun find(what: BySelector): UiObject2 = phone.wait(Until.findObject(what), 4000) ?: throw AssertionError("not on screen: $what")
    private fun tap(what: BySelector) { find(what).click(); Thread.sleep(900) }
    private fun type(field: String, text: String) { tap(By.desc(field)); phone.executeShellCommand("input text ${text.replace(" ", "%s")}"); Thread.sleep(900) }
    private fun hideKeyboard() { if ("mInputShown=true" in phone.executeShellCommand("dumpsys input_method")) { phone.pressBack(); Thread.sleep(500) } }
    private fun reach(what: BySelector): UiObject2 {
        val w = phone.displayWidth; val h = phone.displayHeight
        repeat(9) {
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
            tap(By.text("Health")); shot("health-$look")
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
        open("lemon-light"); tap(By.text("Health"))
        tap(By.descStartsWith("Not taken yet")); shot("taken")
        assertTrue(Store.data.doses(Store.date).all { it.isDone }); find(By.descStartsWith("Taken, 11"))
        tap(By.descStartsWith("Medicine at 8")); shot("medicine-info"); phone.click(phone.displayWidth / 2, phone.displayHeight * 7 / 10)
        assertTrue(phone.wait(Until.gone(By.text("1 capsule")), 3000)); Thread.sleep(600)
        tap(By.desc("2 L, empty")); shot("water-tapped"); assertTrue(Store.data.cups(Store.today) == 8); find(By.desc("2 L, full")); shot("water-full")
        tap(By.desc("Add")); shot("medicine-new")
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
}
