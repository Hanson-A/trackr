package com.hanson.trackr

import android.annotation.SuppressLint
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

// The pieces every screen is made of, the same sizes as in the iPhone app.

@Composable
fun timeText(minutes: Int): String =
    LocalTime.of(minutes / 60, minutes % 60).format(DateTimeFormatter.ofPattern(if (Local24h.current) "HH:mm" else "h:mm a", Locale.US))

/** Icons are drawn a step smaller than the design's numbers. */
@SuppressLint("DiscouragedApi")
@Composable
fun Icon(name: String, size: Dp = 24.dp, color: Color = LocalContentColor.current, modifier: Modifier = Modifier) {
    val id = when (name) {
        "today" -> R.drawable.icon_today; "list" -> R.drawable.icon_list; "repeat" -> R.drawable.icon_repeat
        "pill" -> R.drawable.icon_pill; "drop" -> R.drawable.icon_drop; "you" -> R.drawable.icon_you
        "plus" -> R.drawable.icon_plus; "minus" -> R.drawable.icon_minus; "check" -> R.drawable.icon_check
        "close" -> R.drawable.icon_close; "trash" -> R.drawable.icon_trash; "edit" -> R.drawable.icon_edit
        "flag" -> R.drawable.icon_flag; "dots" -> R.drawable.icon_dots; "down" -> R.drawable.icon_down
        "share" -> R.drawable.icon_share; "bell" -> R.drawable.icon_bell; "left" -> R.drawable.icon_left; "right" -> R.drawable.icon_right
        "search" -> R.drawable.icon_search; "barcode" -> R.drawable.icon_barcode; "star" -> R.drawable.icon_star; "star-on" -> R.drawable.icon_star_on
        "more" -> R.drawable.icon_more; "calculator" -> R.drawable.icon_calculator; "bowl" -> R.drawable.icon_bowl; "burger" -> R.drawable.icon_burger
        "sparkles" -> R.drawable.icon_sparkles; "stats" -> R.drawable.icon_stats; "info" -> R.drawable.icon_info; "coffee" -> R.drawable.icon_coffee; "chocolate" -> R.drawable.icon_chocolate
        "cookie" -> R.drawable.icon_cookie; "milk" -> R.drawable.icon_milk; "icecream" -> R.drawable.icon_icecream; "shake" -> R.drawable.icon_shake; "tea" -> R.drawable.icon_tea
        "can" -> R.drawable.icon_can; "pizza" -> R.drawable.icon_pizza; "soup" -> R.drawable.icon_soup; "noodles" -> R.drawable.icon_noodles; "sushi" -> R.drawable.icon_sushi
        "salad" -> R.drawable.icon_salad; "taco" -> R.drawable.icon_taco; "hotdog" -> R.drawable.icon_hotdog; "fries" -> R.drawable.icon_fries; "sandwich" -> R.drawable.icon_sandwich
        "donut" -> R.drawable.icon_donut; "cake" -> R.drawable.icon_cake; "croissant" -> R.drawable.icon_croissant; "popcorn" -> R.drawable.icon_popcorn; "honey" -> R.drawable.icon_honey
        "cereal" -> R.drawable.icon_cereal; "candy" -> R.drawable.icon_candy; "yogurt" -> R.drawable.icon_yogurt; "rice" -> R.drawable.icon_rice; "shrimp" -> R.drawable.icon_shrimp
        "fish" -> R.drawable.icon_fish; "chicken" -> R.drawable.icon_chicken; "steak" -> R.drawable.icon_steak; "ham" -> R.drawable.icon_ham; "egg" -> R.drawable.icon_egg
        "cheese" -> R.drawable.icon_cheese; "bread" -> R.drawable.icon_bread; "beer" -> R.drawable.icon_beer; "wine" -> R.drawable.icon_wine; "water" -> R.drawable.icon_water
        "bottle" -> R.drawable.icon_bottle; "watermelon" -> R.drawable.icon_watermelon; "banana" -> R.drawable.icon_banana; "grape" -> R.drawable.icon_grape; "cherry" -> R.drawable.icon_cherry
        "orange" -> R.drawable.icon_orange; "avocado" -> R.drawable.icon_avocado; "carrot" -> R.drawable.icon_carrot; "broccoli" -> R.drawable.icon_broccoli; "corn" -> R.drawable.icon_corn
        "nut" -> R.drawable.icon_nut
        "dumbbell" -> R.drawable.icon_dumbbell; "folder-add" -> R.drawable.icon_folder_add; "clipboard" -> R.drawable.icon_clipboard; "timer" -> R.drawable.icon_timer
        "note" -> R.drawable.icon_note; "play" -> R.drawable.icon_play; "pause" -> R.drawable.icon_pause; "trend" -> R.drawable.icon_trend; "fire" -> R.drawable.icon_fire
        "run" -> R.drawable.icon_run; "walk" -> R.drawable.icon_walk; "treadmill" -> R.drawable.icon_treadmill; "route" -> R.drawable.icon_route
        "gauge" -> R.drawable.icon_gauge; "photo" -> R.drawable.icon_photo; "alarm" -> R.drawable.icon_alarm
        "chips" -> R.drawable.icon_chips; "apple" -> R.drawable.icon_apple; "soda" -> R.drawable.icon_soda
        else -> error("no icon called $name")
    }
    androidx.compose.material3.Icon(painterResource(id), null, modifier.size(size * 0.86f), color)
}

@Composable
fun T(text: String, style: TextStyle = Type.body, color: Color = Color.Unspecified, modifier: Modifier = Modifier, lines: Int = Int.MAX_VALUE, align: TextAlign? = null) =
    Text(text, modifier, color = color, style = style, maxLines = lines, overflow = TextOverflow.Ellipsis, textAlign = align)

/** Filled and outlined in one go. */
fun Modifier.box(fill: Color, line: Color, shape: Shape): Modifier =
    clip(shape).background(fill, shape).border(BorderStroke(outlineWidth, line), shape)

@Composable
fun Modifier.scrolls(): Modifier = verticalScroll(rememberScrollState())

/** A tap that squeezes a little, like on the iPhone. */
fun Modifier.tap(label: String? = null, scale: Float = 0.95f, enabled: Boolean = true, role: Role? = Role.Button,
                 holdLabel: String? = null, hold: (() -> Unit)? = null, action: () -> Unit): Modifier = composed {
    val touch = remember { MutableInteractionSource() }
    val pressed by touch.collectIsPressedAsState()
    val size by animateFloatAsState(if (pressed) scale else 1f, spring(0.5f, Spring.StiffnessMediumLow), label = "press")
    graphicsLayer { scaleX = size; scaleY = size }
        .then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier)
        .combinedClickable(touch, null, enabled, role = role, onLongClickLabel = holdLabel, onLongClick = hold, onClick = action)
}

@Composable
fun FlatButton(text: String?, modifier: Modifier = Modifier, icon: String? = null, label: String? = null, quiet: Boolean = false,
               height: Dp = 46.dp, enabled: Boolean = true, action: () -> Unit) {
    val theme = LocalTheme.current
    val color = if (quiet) theme.ink else theme.onAction
    Row(
        modifier.graphicsLayer { alpha = if (enabled) 1f else 0.4f }.tap(label, enabled = enabled, action = action)
            .box(if (quiet) theme.quietButton else theme.action, if (quiet) theme.quietOutline else theme.actionOutline, CircleShape)
            .heightIn(min = height).padding(horizontal = 12.dp),
        Arrangement.Center, Alignment.CenterVertically,
    ) {
        if (icon != null) Icon(icon, 20.dp, color)
        if (icon != null && text != null) Spacer(Modifier.width(7.dp))
        if (text != null) T(text, Type.headline, color, lines = 1)
    }
}

@Composable
fun IconButton(icon: String, label: String, size: Dp = 24.dp, color: Color = LocalTheme.current.ink, action: () -> Unit) =
    Box(Modifier.size(44.dp).tap(label, 0.88f, action = action), Alignment.Center) { Icon(icon, size, color) }

@Composable
fun Toggle(title: String, on: Boolean, modifier: Modifier = Modifier, icon: String? = null, change: (Boolean) -> Unit) {
    val theme = LocalTheme.current
    val haptics = LocalHapticFeedback.current
    Row(
        modifier.fillMaxWidth().heightIn(min = 46.dp).toggleable(on, title) {
            haptics.performHapticFeedback(if (it) HapticFeedbackType.ToggleOn else HapticFeedbackType.ToggleOff); change(it)
        },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) { Icon(icon, color = if (icon == "drop") theme.water else theme.listIcon); Spacer(Modifier.width(14.dp)) }
        T(title, Type.headline, modifier = Modifier.weight(1f))
        val x by animateDpAsState(if (on) 23.5.dp else 3.5.dp, spring(0.6f, Spring.StiffnessMediumLow), label = "knob")
        val track by animateColorAsState(if (on) theme.action else theme.off, label = "track")
        Box(Modifier.size(46.dp, 26.dp).box(track, if (on) theme.actionOutline else theme.outline, CircleShape), Alignment.CenterStart) {
            Box(Modifier.offset(x).size(19.dp).box(
                if (on) theme.knob else if (theme.flat) Color.White else if (theme.isDark) theme.outline else theme.surface,
                if (theme.isDark) Color.Transparent else theme.outline, CircleShape))
        }
    }
}

private fun Modifier.toggleable(on: Boolean, title: String, change: (Boolean) -> Unit): Modifier = composed {
    clickable(remember { MutableInteractionSource() }, null, role = Role.Switch) { change(!on) }
        .semantics(mergeDescendants = true) { contentDescription = title; toggleableState = androidx.compose.ui.state.ToggleableState(on) }
}

private fun checkPath(w: Float, h: Float) = Path().apply { moveTo(w * 0.12f, h * 0.55f); lineTo(w * 0.39f, h * 0.82f); lineTo(w * 0.90f, h * 0.22f) }

/** A check that draws itself. */
@Composable
fun Check(share: Float, color: Color, width: Dp, modifier: Modifier) = Canvas(modifier) {
    if (share <= 0f) return@Canvas
    val measure = PathMeasure().apply { setPath(checkPath(size.width, size.height), false) }
    val part = Path().also { measure.getSegment(0f, measure.length * share, it, true) }
    drawPath(part, color, style = Stroke(width.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
}

/** Little dots flying out when [trigger] goes up. */
fun Modifier.burst(trigger: Int, color: Color, radius: Dp, dots: Int = 8): Modifier = composed {
    val go = remember { Animatable(1f) }
    LaunchedEffect(trigger) { if (trigger > 0) { go.snapTo(0f); go.animateTo(1f, tween(550)) } }
    drawBehind {
        val t = go.value
        if (t >= 1f) return@drawBehind
        val out = 1 - (1 - t) * (1 - t)
        repeat(dots) { i ->
            val a = 2 * PI * i / dots
            val r = radius.toPx() * (0.45f + 0.55f * out)
            drawCircle(color, 2.2.dp.toPx() * (1 - t), center + Offset((cos(a) * r).toFloat(), (sin(a) * r).toFloat()), alpha = 1 - t)
        }
    }
}

/** A small jump when [trigger] goes up. */
fun Modifier.hop(trigger: Int, height: Dp, wait: Int = 0): Modifier = composed {
    val y = remember { Animatable(0f) }
    LaunchedEffect(trigger) {
        if (trigger > 0) { y.animateTo(-1f, tween(130, wait)); y.animateTo(0f, spring(0.4f, Spring.StiffnessMedium)) }
    }
    graphicsLayer { translationY = y.value * height.toPx() }
}

@Composable
fun Tick(on: Boolean, label: String, action: () -> Unit) {
    val theme = LocalTheme.current
    val haptics = LocalHapticFeedback.current
    var ticks by remember { mutableIntStateOf(0) }
    val fill by animateFloatAsState(if (on) 1f else 0f, spring(0.6f, Spring.StiffnessMediumLow), label = "tick")
    Box(
        Modifier.size(44.dp).tap(label, 0.88f) {
            if (!on) ticks++
            haptics.performHapticFeedback(HapticFeedbackType.Confirm)
            action()
        }, Alignment.Center,
    ) {
        Box(Modifier.burst(ticks, if (theme.flat) theme.taken else theme.accentText, 22.dp).hop(ticks, 3.dp).size(23.dp)
            .box(theme.off, if (on) theme.actionOutline else theme.outline, CircleShape), Alignment.Center) {
            Box(Modifier.matchParentSize().graphicsLayer { scaleX = fill; scaleY = fill; alpha = fill.coerceIn(0f, 1f) }
                .background(theme.doneFill, CircleShape).border(outlineWidth, theme.actionOutline, CircleShape))
            Check(fill.coerceIn(0f, 1f), theme.onAction, 2.1.dp, Modifier.size(11.5.dp))
        }
    }
}

@Composable
fun Card(content: @Composable ColumnScope.() -> Unit) {
    val theme = LocalTheme.current
    CompositionLocalProvider(LocalTheme provides theme.insideHero, LocalContentColor provides theme.onHero) {
        Column(Modifier.fillMaxWidth().box(theme.hero, theme.heroOutline, RoundedCornerShape(22.dp)).padding(16.dp),
            Arrangement.spacedBy(14.dp), content = content)
    }
}

@Composable
fun PageTitle(title: String, subtitle: String? = null, modifier: Modifier = Modifier) =
    Column(modifier.fillMaxWidth(), Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) {
        T(title, Type.title, modifier = Modifier.semantics { heading() })
        if (subtitle != null) T(subtitle, Type.sub, LocalTheme.current.secondary)
    }

@Composable
fun SectionTitle(title: String, detail: String? = null) = Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
    T(title, Type.section, modifier = Modifier.weight(1f).semantics { heading() })
    if (detail != null) T(detail, Type.sub, LocalTheme.current.secondary)
}

@Composable
fun Line() = Box(Modifier.fillMaxWidth().height(1.dp).background(LocalTheme.current.divider))

@Composable
fun Note(text: String, modifier: Modifier = Modifier) = T(text, Type.foot, LocalTheme.current.secondary, modifier)

/** The scrolling page a tab uses, with room for the bar at the bottom. */
@Composable
fun Page(content: @Composable ColumnScope.() -> Unit) =
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).statusBarsPadding().imePadding().padding(20.dp, 10.dp, 20.dp, 130.dp),
        Arrangement.spacedBy(22.dp), content = content)

@Composable
fun Field(title: String, prompt: String, text: String, change: (String) -> Unit) {
    val theme = LocalTheme.current
    Column(Modifier.fillMaxWidth().box(theme.surface, theme.outline, RoundedCornerShape(18.dp)).padding(16.dp, 9.dp), Arrangement.spacedBy(2.dp)) {
        T(title, Type.foot, theme.secondary)
        Input(text, change, "e.g. $prompt", title, Type.headline)
    }
}

@Composable
fun Input(text: String, change: (String) -> Unit, prompt: String, label: String, style: TextStyle, modifier: Modifier = Modifier.fillMaxWidth(),
          action: ImeAction = ImeAction.Done, words: Boolean = false, onAction: (() -> Unit)? = null) {
    val theme = LocalTheme.current
    BasicTextField(
        text, change, modifier.semantics { contentDescription = label }, singleLine = true,
        textStyle = style.copy(color = theme.ink), cursorBrush = SolidColor(theme.accentText),
        keyboardOptions = KeyboardOptions(if (words) KeyboardCapitalization.Words else KeyboardCapitalization.Sentences, imeAction = action),
        keyboardActions = if (onAction != null) KeyboardActions { onAction() } else KeyboardActions.Default,
    ) { field ->
        Box(contentAlignment = if (style.textAlign == TextAlign.Center) Alignment.Center else Alignment.CenterStart) {
            if (text.isEmpty()) T(prompt, style, theme.secondary.copy(alpha = 0.7f), lines = 1)
            field()
        }
    }
}

@Composable
fun <V> Choices(options: List<Pair<V, String>>, value: V, change: (V) -> Unit) {
    val theme = LocalTheme.current
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
        for ((option, title) in options) {
            val on = option == value
            Box(
                Modifier.weight(1f).semantics { selected = on }.tap { change(option) }
                    .box(if (on) theme.highlight else theme.surface, if (on && theme.isDark) theme.highlight else theme.outline, CircleShape)
                    .heightIn(min = 36.dp).padding(horizontal = 6.dp), Alignment.Center,
            ) { T(title, Type.subMedium, if (on) theme.onHighlight else theme.ink, lines = 1) }
        }
    }
}

@Composable
fun WeekdayPicker(days: Set<Int>, change: (Set<Int>) -> Unit) {
    val theme = LocalTheme.current
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
        for (day in 1..7) {
            val on = day in days
            Box(Modifier.semantics { selected = on }.tap(Day.names[day - 1]) { change(if (on) days - day else days + day) }.size(36.dp)
                .box(if (on) theme.highlight else theme.surface, theme.outline, CircleShape), Alignment.Center) {
                T(Day.letters[day - 1], Type.subMedium, if (on) theme.onHighlight else theme.ink)
            }
        }
    }
}

/** A rounded value you tap to change. */
@Composable
fun Chip(text: String, label: String = text, icon: String? = null, height: Dp = 36.dp, action: () -> Unit) {
    val theme = LocalTheme.current
    Row(Modifier.tap(label, action = action).box(theme.quietButton, theme.quietOutline, CircleShape).heightIn(min = height).padding(horizontal = 14.dp),
        Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        T(text, Type.subMedium, theme.ink, lines = 1)
        if (icon != null) Icon(icon, 16.dp, theme.ink)
    }
}

@Composable
fun Stepper(title: String, value: String, less: () -> Unit, more: () -> Unit) {
    val theme = LocalTheme.current
    Row(Modifier.fillMaxWidth().heightIn(min = 46.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        T(title, Type.headline, modifier = Modifier.weight(1f))
        T(value, Type.headline)
        Row(Modifier.box(theme.quietButton, theme.quietOutline, CircleShape), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.tap("Less $title", 0.85f, action = less).size(42.dp, 34.dp), Alignment.Center) { Icon("minus", 18.dp, theme.ink) }
            Box(Modifier.size(1.dp, 16.dp).background(theme.notTaken))
            Box(Modifier.tap("More $title", 0.85f, action = more).size(42.dp, 34.dp), Alignment.Center) { Icon("plus", 18.dp, theme.ink) }
        }
    }
}

// Picking times and days

@Composable
fun TimeValue(minutes: Int, label: String, change: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Chip(timeText(minutes), "$label, ${timeText(minutes)}") { open = true }
    if (open) TimeDialog(minutes, { open = false }, change)
}

@Composable
fun TimeRow(title: String, minutes: Int, modifier: Modifier = Modifier, extra: @Composable () -> Unit = {}, change: (Int) -> Unit) =
    Row(modifier.fillMaxWidth().heightIn(min = 46.dp), verticalAlignment = Alignment.CenterVertically) {
        T(title, Type.headline, modifier = Modifier.weight(1f)); TimeValue(minutes, title, change); extra()
    }

@Composable
private fun TimeDialog(minutes: Int, close: () -> Unit, change: (Int) -> Unit) {
    val theme = LocalTheme.current
    val state = rememberTimePickerState(minutes / 60, minutes % 60, Local24h.current)
    Dialog(close) {
        Column(Modifier.box(if (theme.isDark) theme.card else theme.background, theme.outline, RoundedCornerShape(28.dp)).padding(20.dp),
            Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally) {
            TimePicker(state)
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                FlatButton("Cancel", Modifier.weight(1f), quiet = true, action = close)
                FlatButton("Set", Modifier.weight(1f)) { change(state.hour * 60 + state.minute); close() }
            }
        }
    }
}

@Composable
fun DateRow(title: String, day: String, change: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val date = Day.date(day) ?: LocalDate.now()
    val text = if (day == Store.today) "Today" else date.format(DateTimeFormatter.ofPattern("EEE, MMM d", Locale.US))
    Row(Modifier.fillMaxWidth().heightIn(min = 46.dp), verticalAlignment = Alignment.CenterVertically) {
        T(title, Type.headline, modifier = Modifier.weight(1f)); Chip(text, "$title, $text") { open = true }
    }
    if (open) {
        val state = rememberDatePickerState(date.atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli())
        DatePickerDialog({ open = false }, {
            Box(Modifier.padding(12.dp)) {
                FlatButton("Set", Modifier.width(110.dp)) {
                    state.selectedDateMillis?.let { change(Day.key(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate())) }
                    open = false
                }
            }
        }) { DatePicker(state) }
    }
}

/** Google's own pickers and menus, in the theme's colours. */
@Composable
fun Themed(theme: Theme, content: @Composable () -> Unit) {
    val panel = if (theme.isDark) theme.card else theme.background
    val soft = if (theme.flat || theme.isDark) theme.quietButton else theme.surface
    val base = if (theme.isDark) darkColorScheme() else lightColorScheme()
    val colors = base.copy(
        primary = theme.action, onPrimary = theme.onAction, primaryContainer = theme.highlight, onPrimaryContainer = theme.onHighlight,
        tertiaryContainer = theme.highlight, onTertiaryContainer = theme.onHighlight,
        secondaryContainer = theme.highlight, onSecondaryContainer = theme.onHighlight,
        background = theme.background, onBackground = theme.ink, surface = panel, onSurface = theme.ink, onSurfaceVariant = theme.secondary,
        surfaceContainer = panel, surfaceContainerHigh = panel, surfaceContainerHighest = soft, surfaceContainerLow = panel,
        outline = if (theme.flat) theme.notTaken else theme.outline, outlineVariant = theme.divider, error = theme.urgent,
    )
    val plain = Typography()
    fun TextStyle.inter() = copy(fontFamily = Inter)
    val type = Typography(
        displayLarge = plain.displayLarge.inter(), displayMedium = plain.displayMedium.inter(), displaySmall = plain.displaySmall.inter(),
        headlineLarge = plain.headlineLarge.inter(), headlineMedium = plain.headlineMedium.inter(), headlineSmall = plain.headlineSmall.inter(),
        titleLarge = plain.titleLarge.inter(), titleMedium = plain.titleMedium.inter(), titleSmall = plain.titleSmall.inter(),
        bodyLarge = plain.bodyLarge.inter(), bodyMedium = plain.bodyMedium.inter(), bodySmall = plain.bodySmall.inter(),
        labelLarge = plain.labelLarge.inter(), labelMedium = plain.labelMedium.inter(), labelSmall = plain.labelSmall.inter(),
    )
    MaterialTheme(colors, typography = type) {
        CompositionLocalProvider(LocalTheme provides theme, LocalContentColor provides theme.ink, LocalTextStyle provides Type.body, content = content)
    }
}
