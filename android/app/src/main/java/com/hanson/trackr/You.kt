package com.hanson.trackr

import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.Crossfade
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider

/** The pages behind the You tab. */
enum class YouPage(val title: String, val icon: String) {
    Goals("Daily goals", "calculator"), Colours("Colours", "sparkles"), Reminders("Reminders", "bell"), Training("Workouts", "dumbbell"), Backup("Your data", "share"), About("About Trackr", "info")
}

@Composable
fun YouScreen() {
    BackHandler(Store.youPage != null) { Store.youPage = null }
    Crossfade(Store.youPage, label = "page") { page ->
        if (page == null) YouList() else Page {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                IconButton("left", "Back", 22.dp) { Store.youPage = null }
                Box(Modifier.weight(1f), Alignment.Center) { T(page.title, Type.headline) }
                Spacer(Modifier.size(44.dp))
            }
            when (page) {
                YouPage.Goals -> GoalsPage()
                YouPage.Colours -> ThemePicker()
                YouPage.Reminders -> RemindersPage()
                YouPage.Training -> TrainingPage()
                YouPage.Backup -> BackupPage()
                YouPage.About -> AboutPage()
            }
        }
    }
}

@Composable
private fun YouList() = Page {
    val theme = LocalTheme.current
    val settings = Store.data.settings
    val focus = LocalFocusManager.current
    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
        Box(Modifier.size(60.dp).box(theme.highlight, if (theme.isDark) theme.highlight else theme.outline, CircleShape), Alignment.Center) {
            T(settings.name.trim().take(1).uppercase().ifEmpty { "?" }, Type.title, theme.onHighlight)
        }
        Input(settings.name, { Store.settings { copy(name = it) } }, "Your name", "Your name", Type.title.copy(textAlign = TextAlign.Center), words = true) { focus.clearFocus() }
    }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        SectionTitle("Show in app")
        Toggle("Nutrition", settings.showNutrition, icon = "apple") { Store.settings { copy(showNutrition = it) } }
        Line()
        Toggle("Medicine", settings.showMedicine, icon = "pill") { Store.settings { copy(showMedicine = it) } }
        Line()
        Toggle("Water", settings.showWater, icon = "drop") { Store.settings { copy(showWater = it) } }
        Line()
        Toggle("Workouts", settings.showWorkouts, icon = "dumbbell") { Store.settings { copy(showWorkouts = it) } }
    }
    Column {
        SectionTitle("Settings")
        val pages = YouPage.entries.filter { (it != YouPage.Goals || settings.showNutrition || settings.showWater) && (it != YouPage.Training || settings.showWorkouts) }
        for (page in pages) {
            Row(Modifier.fillMaxWidth().heightIn(min = 50.dp).tap(scale = 0.98f) { Store.youPage = page }, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                Icon(page.icon, 24.dp, theme.listIcon)
                T(page.title, Type.headline, modifier = Modifier.weight(1f))
                // What's set now, where one word says it.
                when (page) {
                    YouPage.Goals -> if (settings.showNutrition) T("${big(settings.calorieGoal)} Cals", color = theme.secondary)
                    YouPage.Colours -> T(settings.theme.name, color = theme.secondary)
                    else -> {}
                }
                Icon("right", 18.dp, theme.secondary)
            }
            if (page != pages.last()) Line()
        }
    }
}

@Composable
private fun RemindersPage() {
    val settings = Store.data.settings
    val context = LocalContext.current
    val ask = rememberNotificationAsk()
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Toggle("Remind me to plan my day", settings.planReminder) { Store.settings { copy(planReminder = it) }; if (it) ask() }
        Note("Every morning, to add anything extra on top of your routines.")
        if (settings.planReminder) TimeRow("At", settings.planAt) { Store.settings { copy(planAt = it) } }
        // Checked again each time the clock ticks, so it goes away once they're allowed.
        val allowed = remember(Store.now) { Reminders.allowed(context) }
        if (!allowed) {
            Note("Notifications are off for Trackr, so no reminders can show.", Modifier.padding(vertical = 6.dp))
            FlatButton("Turn on notifications", Modifier.fillMaxWidth(), "bell", quiet = true, height = 44.dp) {
                context.startActivity(Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, context.packageName))
            }
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle("If reminders come late")
        val held = remember(Store.now) { Reminders.held(context) }
        Note(if (held) "Your phone may hold Trackr back to save battery. Letting it run is the best fix, and it hardly uses any." else "Trackr is allowed to run whenever a reminder is due.")
        if (held) FlatButton("Let Trackr run in the background", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) {
            @android.annotation.SuppressLint("BatteryLife")
            val ask = Intent(android.provider.Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, android.net.Uri.parse("package:${context.packageName}"))
            runCatching { context.startActivity(ask) }.onFailure { context.startActivity(Intent(android.provider.Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) }
        }
        var sent by remember { mutableStateOf(false) }
        FlatButton(if (sent) "One is coming in a minute" else "Send me a test in 1 minute", Modifier.fillMaxWidth(), "bell", quiet = true, height = 44.dp, enabled = !sent) { ask(); Reminders.test(context); sent = true }
        Note("Close the app and lock the phone to see it come through. On Samsung, also check that Trackr isn't under Sleeping apps in the battery settings.")
    }
}

@Composable
private fun TrainingPage() {
    val settings = Store.data.settings
    Column {
        Stepper("Rest between sets", "${settings.restSeconds} s", { Store.settings { copy(restSeconds = maxOf(15, restSeconds - 15)) } }) { Store.settings { copy(restSeconds = minOf(300, restSeconds + 15)) } }
        Line()
        Row(Modifier.heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
            T("Run distances in", Type.headline, modifier = Modifier.weight(1f))
            Box(Modifier.width(150.dp)) { Choices(listOf(false to "km", true to "miles"), settings.miles) { Store.settings { copy(miles = it) } } }
        }
    }
}

@Composable
private fun BackupPage() {
    val context = LocalContext.current
    var erasing by remember { mutableStateOf(false) }
    var opened by remember { mutableStateOf<AppData?>(null) }
    var unreadable by remember { mutableStateOf(false) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) { opened = Store.read(context, uri); unreadable = opened == null }
    }

    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Note("Everything you add stays on this phone. Deleting the app deletes it too, so export it first if you want to keep it. The export has your runs, but not their maps.")
        FlatButton("Export my data", Modifier.fillMaxWidth(), "share", quiet = true, height = 44.dp) {
            val uri = FileProvider.getUriForFile(context, "com.hanson.trackr.files", Store.backup(context))
            val send = Intent(Intent.ACTION_SEND).setType("application/json").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            context.startActivity(Intent.createChooser(send, "Trackr backup"))
        }
        FlatButton("Restore a backup", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { picker.launch(arrayOf("application/json", "application/octet-stream", "text/*")) }
        FlatButton("Erase everything", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { erasing = true }
    }
    if (erasing) Ask("Erase everything in the app?", "This can't be undone.", "Erase everything", { erasing = false }) { Store.change { AppData() }; Routes.deleteAll(context) }
    opened?.let { backup -> Ask("Replace what's in the app with this backup?", "What's here now will be gone.", "Replace", { opened = null }) { Store.change { backup } } }
    if (unreadable) Ask("That file isn't a Trackr backup", "Pick a file you exported from Trackr.", "OK", { unreadable = false }) {}
}

@Composable
private fun AboutPage() {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { T("Trackr ${BuildConfig.VERSION_NAME}", Type.big); T("Everything stays on this phone.") }
    Note("Food data from the USDA food database and Open Food Facts (openfoodfacts.org), available under the Open Database License.")
    Note("Maps by OpenFreeMap, © OpenMapTiles, with data from OpenStreetMap (openstreetmap.org/copyright).")
    Note("Exercise data by RepDB (repdb.co). Some exercise drawings adapted from Everkinetic via open-exercise-muscles, CC BY-SA 4.0. Exercise list and photos from free-exercise-db.")
    Note("Icons from Lucide, Tabler and Hugeicons.")
}
