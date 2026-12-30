package com.hanson.trackr

import android.content.Intent
import android.graphics.drawable.ColorDrawable
import android.os.Bundle
import android.text.format.DateFormat
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.HazeTint
import dev.chrisbanes.haze.hazeEffect
import dev.chrisbanes.haze.hazeSource
import dev.chrisbanes.haze.rememberHazeState
import kotlinx.coroutines.delay
import java.time.LocalDateTime

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (BuildConfig.DEBUG) intent.getStringExtra("demo")?.let { Store.show(Demo.data(it)) }
        if (savedInstanceState == null) follow(intent)
        setContent { Root() }
    }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); follow(intent) }

    private fun follow(intent: Intent) {
        when (intent.getStringExtra("open")) {
            "plan" -> Store.planning = true
            "workout" -> { Store.goTo = Tab.Workouts; Store.training = Store.data.activeWorkout != null }
            "run" -> { Store.goTo = Tab.Workouts; RunEngine.showing = RunEngine.live != null }
        }
    }

    override fun onResume() { super.onResume(); Store.now = LocalDateTime.now(); Reminders.refresh(this) }

    @Composable
    private fun Root() {
        val theme = Theme.of(Store.data.settings.theme, Store.data.settings.isDark(isSystemInDarkTheme()))
        LaunchedEffect(theme) {
            val clear = Color.Transparent.toArgb()
            val style = if (theme.isDark) SystemBarStyle.dark(clear) else SystemBarStyle.light(clear, clear)
            enableEdgeToEdge(style, style)
            window.setBackgroundDrawable(ColorDrawable(theme.background.toArgb()))
        }
        LaunchedEffect(Unit) { while (true) { delay(15_000); Store.now = LocalDateTime.now() } }
        Themed(theme) {
            CompositionLocalProvider(Local24h provides DateFormat.is24HourFormat(this)) {
                Box(Modifier.fillMaxSize().background(theme.background)) {
                    if (Store.data.settings.welcomed) Tabs() else WelcomeScreen()
                    Splash()
                }
            }
        }
    }
}

enum class Tab(val icon: String) { Today("today"), Health("pill"), Workouts("dumbbell"), You("you") }

@Composable
private fun Tabs() {
    val theme = LocalTheme.current
    val settings = Store.data.settings
    val tabs = Tab.entries.filter { (it != Tab.Health || settings.showNutrition || settings.showMedicine || settings.showWater) && (it != Tab.Workouts || settings.showWorkouts) }
    var picked by remember { mutableStateOf(Tab.Today) }
    val tab = if (picked in tabs) picked else Tab.Today
    var adding by remember { mutableStateOf(false) }
    val haze = rememberHazeState()

    LaunchedEffect(Store.goTo) { Store.goTo?.let { picked = it; Store.goTo = null } }
    LaunchedEffect(tab) { if (tab != Tab.You) Store.youPage = null }
    LaunchedEffect(Store.planning) { if (Store.planning) { adding = false; picked = Tab.Today } }
    Box(Modifier.fillMaxSize()) {
        Crossfade(tab, Modifier.fillMaxSize().hazeSource(haze).background(theme.background), tween(180), label = "tab") {
            when (it) {
                Tab.Today -> TodayScreen()
                Tab.Health -> if (settings.showNutrition) NutritionScreen() else HealthScreen()
                Tab.Workouts -> WorkoutsScreen()
                Tab.You -> YouScreen()
            }
        }
        // Keeps the clock readable while a page scrolls under it.
        Box(Modifier.fillMaxWidth().windowInsetsTopHeight(WindowInsets.statusBars).background(theme.background.copy(alpha = 0.92f)))
        BottomBar(tab, tabs, haze, Modifier.align(Alignment.BottomCenter), { picked = it }) { adding = true }
        FullScreen(Store.training && Store.data.activeWorkout != null, { Store.training = false }) { ActiveWorkoutScreen() }
        FullScreen(RunEngine.showing, { RunEngine.close() }) { RunScreen() }
    }
    if (adding) Sheet({ adding = false }) { AddSheet(if (tab == Tab.Workouts) Kind.Workout else if (tab != Tab.Health) Kind.Task else if (settings.showNutrition) Kind.Food else if (settings.showMedicine) Kind.Medicine else Kind.Task) }
    if (Store.planning) Sheet({ Store.planning = false }) { PlanSheet() }
}

/** The only see-through part of the app, like the glass bar on the iPhone. */
@Composable
private fun BottomBar(tab: Tab, tabs: List<Tab>, haze: HazeState, modifier: Modifier, pick: (Tab) -> Unit, add: () -> Unit) {
    val theme = LocalTheme.current
    val glass = if (theme.isDark) Color(0xFF2C2C30) else Color.White
    Row(modifier.fillMaxWidth().navigationBarsPadding().padding(20.dp, 0.dp, 20.dp, 10.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        BoxWithConstraints(
            Modifier.weight(1f).height(62.dp).clip(CircleShape).hazeEffect(haze) {
                blurRadius = 18.dp
                noiseFactor = 0f
                backgroundColor = theme.background
                tints = listOf(HazeTint(glass.copy(alpha = if (theme.isDark) 0.62f else 0.66f)))
                fallbackTint = HazeTint(glass.copy(alpha = 0.95f))
            }.border(1.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = if (theme.isDark) 0.22f else 0.9f), Color.Gray.copy(alpha = 0.16f))), CircleShape),
        ) {
            val width = (maxWidth - 8.dp) / tabs.size
            val x by animateDpAsState(4.dp + width * tabs.indexOf(tab), spring(0.72f, Spring.StiffnessMediumLow), label = "bubble")
            Box(Modifier.offset(x, 4.dp).size(width, 54.dp).background((if (theme.isDark) Color.White else Color.Black).copy(alpha = if (theme.isDark) 0.13f else 0.07f), CircleShape))
            Row(Modifier.padding(horizontal = 4.dp)) {
                for (item in tabs) {
                    val on = item == tab
                    val color = if (on) theme.accentText else theme.ink
                    Column(Modifier.size(width, 62.dp).semantics { selected = on }.tap(scale = 0.92f) { pick(item) },
                        Arrangement.spacedBy(1.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                        val food = item == Tab.Health && Store.data.settings.showNutrition
                        Icon(if (food) "apple" else item.icon, 30.dp, color)
                        T(if (food) "Nutrition" else item.name, Type.tiny, color)
                    }
                }
            }
        }
        Box(Modifier.tap("Add", 0.88f, action = add).size(48.dp).box(theme.action, theme.actionOutline, CircleShape), Alignment.Center) { Icon("plus", 22.dp, theme.onAction) }
    }
}
