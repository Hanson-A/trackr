package com.hanson.trackr

import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.sin

private val line = Stroke(3.4f, cap = StrokeCap.Round, join = StrokeJoin.Round)

private fun box(x: Float, y: Float, w: Float, h: Float, r: Float) = Path().apply { addRoundRect(RoundRect(Rect(Offset(x, y), Size(w, h)), CornerRadius(r))) }

/** The pill bottle on Nutrition, drawn in the theme's colours on a sheet 76 high. */
@Composable
fun PillBottle(height: Dp = 90.dp) {
    val theme = LocalTheme.current
    Canvas(Modifier.size(height * 66 / 76, height)) {
        scale(size.height / 76, Offset.Zero) {
            val bottle = Path().apply {
                moveTo(12f, 19f); lineTo(12f, 22.5f); cubicTo(12f, 25.1f, 6f, 27.5f, 6f, 33.5f); lineTo(6f, 65f)
                arcTo(Rect(6f, 58f, 20f, 72f), 180f, -90f, false); lineTo(39f, 72f); arcTo(Rect(32f, 58f, 46f, 72f), 90f, -90f, false)
                lineTo(46f, 33.5f); cubicTo(46f, 27.5f, 40f, 25.1f, 40f, 22.5f); lineTo(40f, 19f)
            }
            drawPath(bottle, theme.surface)
            val label = Path().apply {
                moveTo(6f, 37f); lineTo(27f, 37f); arcTo(Rect(24f, 37f, 30f, 43f), 270f, 90f, false)
                lineTo(30f, 54f); arcTo(Rect(24f, 51f, 30f, 57f), 0f, 90f, false); lineTo(6f, 57f)
            }
            drawPath(label, theme.highlight); drawPath(label, theme.ink, style = line); drawPath(bottle, theme.ink, style = line)
            val cap = box(7f, 4f, 38f, 15f, 4.5f)
            drawPath(cap, theme.surface); drawPath(cap, theme.ink, style = line)
            for (x in listOf(16.5f, 26f, 35.5f)) drawLine(theme.ink, Offset(x, 9.5f), Offset(x, 13.5f), 3.4f, StrokeCap.Round)
            val pill = box(-11.5f, -6f, 23f, 12f, 6f)
            for ((x, y, turn) in listOf(Triple(38f, 57f, -52f), Triple(51f, 67f, 0f))) translate(x, y) {
                rotate(turn, Offset.Zero) {
                    // A gap in the background's colour, so it reads as being in front.
                    drawPath(pill, theme.background, style = Stroke(9f)); drawPath(pill, theme.background)
                    clipRect(-12f, -7f, 0f, 7f) { drawPath(pill, theme.ink) }
                    drawPath(pill, theme.ink, style = line)
                }
            }
        }
    }
}

/** A water bottle that fills to [level], from 0 to 1, with a small wave as it rises. */
@Composable
fun WaterBottle(level: Double, height: Dp = 90.dp) {
    val theme = LocalTheme.current
    val full by animateFloatAsState(level.coerceIn(0.0, 1.0).toFloat(), spring(0.72f, 40f, 0.0005f), label = "water")
    Canvas(Modifier.size(height * 46 / 76, height)) {
        scale(size.height / 76, Offset.Zero) {
            val bottle = Path().apply {
                moveTo(15f, 15f); lineTo(15f, 19.5f); cubicTo(15f, 23f, 7f, 25.5f, 7f, 32.5f); lineTo(7f, 65f)
                arcTo(Rect(7f, 58f, 21f, 72f), 180f, -90f, false); lineTo(32f, 72f); arcTo(Rect(25f, 58f, 39f, 72f), 90f, -90f, false)
                lineTo(39f, 32.5f); cubicTo(39f, 25.5f, 31f, 23f, 31f, 19.5f); lineTo(31f, 15f); close()
            }
            drawPath(bottle, theme.surface)
            if (full > 0.001f) {
                // Full reaches the neck, with nothing left to ripple. The wave only rolls while the level moves.
                val now = minOf(1.02f, full)
                val top = 72 - now * 57.5f
                val swell = 1.7f * minOf(1f, (1.02f - now) * 12)
                val water = Path().apply {
                    moveTo(0f, 76f)
                    for (x in 0..46) lineTo(x.toFloat(), top + sin(x / 32.0 * 2 * PI + full * 10 * PI).toFloat() * swell)
                    lineTo(46f, 76f); close()
                }
                clipPath(bottle) { drawPath(water, theme.water) }
            }
            drawPath(bottle, theme.ink, style = line)
            val cap = box(12.5f, 4f, 21f, 11f, 3.5f)
            drawPath(cap, theme.surface); drawPath(cap, theme.ink, style = line)
        }
    }
}

/** Medication and water side by side. Medicine is for today, and water for any day that isn't ahead. */
@Composable
fun Bottles(day: String) {
    val data = Store.data
    val today = Store.today
    val medicine = data.settings.showMedicine && day == today
    val water = data.settings.showWater && day <= today
    if (!medicine && !water) return
    var medicating by remember { mutableStateOf(false) }
    var watering by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), Arrangement.spacedBy(12.dp)) {
        if (medicine) {
            val doses = data.doses(Store.date)
            val taken = doses.count { it.isDone }
            Bottle("Medication", if (doses.isEmpty()) "Add yours" else if (taken == doses.size) "All taken" else "$taken of ${doses.size} taken", { medicating = true }, Modifier.weight(1f)) { PillBottle() }
        }
        if (water) {
            val ml = data.water(day)
            val goal = data.settings.waterMl.coerceAtLeast(1).toDouble()
            Bottle("Water", Water.progress(ml, goal), { watering = true }, Modifier.weight(1f), "Log water") { WaterBottle(ml / goal) }
        }
    }
    if (medicating) Sheet({ medicating = false }) { MedicationSheet() }
    if (watering) Sheet({ watering = false }) { WaterSheet(day) }
}

@Composable
private fun Bottle(title: String, detail: String, open: () -> Unit, modifier: Modifier, button: String? = null, picture: @Composable () -> Unit) =
    Column(modifier, Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
        Column(Modifier.fillMaxWidth().tap("$title, $detail", action = open), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
            T(title, Type.headline); picture(); T(detail, Type.sub, LocalTheme.current.secondary)
        }
        if (button != null) FlatButton(button, Modifier.width(124.dp), height = 40.dp, action = open)
    }

// Medication

/** Every medicine with its times. Tick a time to log it, tap a medicine to change it. */
@Composable
private fun MedicationSheet() {
    val theme = LocalTheme.current
    val medicines = Store.data.medicines
    var editing by remember { mutableStateOf<Medicine?>(null) }
    var deleting by remember { mutableStateOf<Medicine?>(null) }
    var adding by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        SheetTop("Medication")
        Column(Modifier.scrolls().navigationBarsPadding().padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            if (medicines.isEmpty()) Column(Modifier.padding(vertical = 24.dp), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
                PillBottle(110.dp)
                T("Nothing here yet. Add what you take and when, and tick it off each day.", color = theme.secondary, align = TextAlign.Center)
            }
            for (medicine in medicines) key(medicine.id) {
                MedicineRow(medicine, { editing = medicine }) { deleting = medicine }
                if (medicine.id != medicines.last().id) Line()
            }
            FlatButton("Add a medicine", Modifier.fillMaxWidth().padding(top = 20.dp), "plus", quiet = medicines.isNotEmpty()) { adding = true }
        }
    }
    editing?.let { one -> Sheet({ editing = null }) { MedicineForm(one) } }
    if (adding) Sheet({ adding = false }) { MedicineForm(Medicine(), showsList = false) }
    deleting?.let { AskDelete(it) { deleting = null } }
}

@Composable
private fun MedicineRow(medicine: Medicine, edit: () -> Unit, delete: () -> Unit) {
    val theme = LocalTheme.current
    var menu by remember { mutableStateOf(false) }
    val doses = Store.data.doses(Store.date).filter { (it.source as? DayRow.Source.Dose)?.id == medicine.id }
    Row(Modifier.fillMaxWidth().padding(vertical = 18.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f).tap(listOf(medicine.name, medicine.dose).filter { it.isNotEmpty() }.joinToString(), holdLabel = "Edit or delete", hold = { menu = true }, action = edit),
            Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
            Icon("pill", 52.dp, theme.ink)
            T(medicine.name, Type.headline, align = TextAlign.Center)
            if (medicine.dose.isNotEmpty()) T(medicine.dose, Type.foot, theme.secondary, align = TextAlign.Center)
        }
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for (dose in doses) {
                val time = timeText(dose.minutes ?: 0)
                val toggle = { Store.change { toggle(dose, Store.today) } }
                Row(Modifier.tap("${medicine.name} at $time", 0.96f, action = toggle), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                    Box(Modifier.size(104.dp, 40.dp).box(theme.surface, theme.outline, RoundedCornerShape(14.dp)), Alignment.Center) { T(time, Type.headline, lines = 1) }
                    Tick(dose.isDone, "${if (dose.isDone) "Taken" else "Not taken yet"}, ${medicine.name}, $time", toggle)
                }
            }
        }
        Box {
            IconButton("dots", "Options for ${medicine.name}", 20.dp) { menu = true }
            DropdownMenu(menu, { menu = false }) {
                DropdownMenuItem({ T("Edit") }, { menu = false; edit() })
                DropdownMenuItem({ T("Delete") }, { menu = false; delete() })
            }
        }
    }
}

// Water

@Composable
private fun WaterSheet(day: String) {
    val theme = LocalTheme.current
    val haptics = LocalHapticFeedback.current
    val focus = LocalFocusManager.current
    val total = Store.data.water(day)
    val goal = Store.data.settings.waterMl.coerceAtLeast(1).toDouble()
    // Nothing until you type it or pick one.
    var amount by remember { mutableDoubleStateOf(0.0) }
    var emptying by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        SheetTop("Log water")
        Column(Modifier.scrolls().imePadding().navigationBarsPadding().padding(20.dp), Arrangement.spacedBy(24.dp)) {
            Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
                WaterBottle(total / goal, 130.dp)
                T(Water.progress(total, goal), Type.big, modifier = Modifier.semantics { contentDescription = "${Water.text(total)} of ${Water.text(goal)}" })
            }
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                    T("Amount", Type.headline, modifier = Modifier.weight(1f))
                    Box(Modifier.width(96.dp).box(theme.surface, theme.outline, RoundedCornerShape(12.dp)).padding(8.dp, 7.dp), Alignment.Center) {
                        NumberInput(amount, "Amount", { amount = it.coerceIn(0.0, 5000.0) }, Modifier.fillMaxWidth(), decimals = false)
                    }
                    T("ml", color = theme.secondary)
                }
                Choices(listOf(250.0 to "250 ml", 500.0 to "500 ml"), amount) { focus.clearFocus(); amount = it }
            }
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                FlatButton("Log water", Modifier.fillMaxWidth(), enabled = amount >= 1) {
                    focus.clearFocus()
                    haptics.performHapticFeedback(if (total < goal && total + amount >= goal) HapticFeedbackType.Confirm else HapticFeedbackType.ContextClick)
                    val ml = amount
                    Store.change { drink(ml, day, if (day == Store.today) Moment.now() else null) }
                    amount = 0.0
                }
                if (total > 0) FlatButton("Empty it", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { emptying = true }
            }
            val sips = Store.data.waterLog[day].orEmpty().reversed()
            if (sips.isNotEmpty()) Column {
                SectionTitle("Logged")
                for (sip in sips) key(sip.id) {
                    Row(Modifier.fillMaxWidth().heightIn(min = 46.dp), verticalAlignment = Alignment.CenterVertically) {
                        T(Water.text(sip.ml), Type.headline, modifier = Modifier.weight(1f))
                        if (sip.at != null) T(timeText(Moment.minutes(sip.at)), color = theme.secondary)
                        IconButton("close", "Remove ${Water.text(sip.ml)}", 16.dp) { Store.change { unDrink(sip.id, day) } }
                    }
                    if (sip.id != sips.last().id) Line()
                }
            }
        }
    }
    if (emptying) Ask("Empty the bottle?", "This removes the ${Water.text(total)} logged for this day.", "Empty", { emptying = false }) { Store.change { copy(waterLog = waterLog - day) } }
}
