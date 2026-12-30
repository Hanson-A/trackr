package com.hanson.trackr

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.roundToInt

/** "Lose 1.5 lb a week", or the same in kilograms. */
fun paceText(pounds: Double, kg: Boolean): String {
    val amount = abs(if (kg) pounds / BodyInfo.POUNDS_IN_KG else pounds)
    if (amount <= 0.04) return "Stay the same weight"
    return "${if (pounds < 0) "Lose" else "Gain"} ${num(amount)} ${if (kg) "kg" else "lb"} a week"
}

/** The goals you're working with. Changing them happens on You. */
@Composable
fun GoalsGlance() {
    val settings = Store.data.settings
    val close = LocalClose.current
    @Composable fun row(name: String, value: String) = Row(Modifier.fillMaxWidth().heightIn(min = 46.dp), verticalAlignment = Alignment.CenterVertically) {
        T(name, Type.headline, modifier = Modifier.weight(1f)); T(value, Type.headline)
    }
    Column(Modifier.fillMaxSize()) {
        SheetTop("My goals")
        Column(Modifier.scrolls().navigationBarsPadding().padding(20.dp), Arrangement.spacedBy(20.dp)) {
            Card { Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                T("${big(settings.calorieGoal)} Cals a day", Type.big)
                T(paceText(settings.body.weekly, settings.weightInKg))
            } }
            Column {
                row("Protein", "${settings.proteinGoal} g"); Line(); row("Carbs", "${settings.carbsGoal} g"); Line(); row("Fat", "${settings.fatGoal} g")
                if (settings.showWater) { Line(); row("Water", Water.text(settings.waterMl.toDouble())) }
            }
            FlatButton("Edit goals", Modifier.fillMaxWidth()) { Store.youPage = YouPage.Goals; Store.goTo = Tab.You; close() }
        }
    }
}

private enum class Aiming { Lose, Keep, Gain }

/** Everything about goals: the numbers you use, and a calculator to work them out. */
@Composable
fun GoalsPage() {
    val settings = Store.data.settings
    var kg by remember { mutableDoubleStateOf(Store.data.weights.lastOrNull()?.kg ?: 0.0) }
    if (settings.showNutrition) {
        Numbers(settings)
        AboutYou(settings, kg) { kg = it }
        ActivityLevels(settings)
        Pace(settings)
        if (kg in 35.0..350.0) Suggestion(settings, kg)
    }
    if (settings.showWater) Column {
        SectionTitle("Water")
        Stepper("Water", Water.text(settings.waterMl.toDouble()), { Store.settings { copy(waterMl = maxOf(1000, waterMl - 200)) } }) { Store.settings { copy(waterMl = minOf(5000, waterMl + 200)) } }
    }
    if (settings.showNutrition) Note("The suggestion is an estimate from the Mifflin-St Jeor formula, for adults who aren't pregnant. If you have a health condition, check with a doctor or dietitian first.")
}

@Composable
private fun Numbers(settings: AppSettings) = Column {
    SectionTitle("What I'm using")
    NumberRow("Calories", settings.calorieGoal, " ") { Store.settings { copy(calorieGoal = it) } }; Line()
    NumberRow("Protein", settings.proteinGoal, "g") { Store.settings { copy(proteinGoal = it) } }; Line()
    NumberRow("Carbs", settings.carbsGoal, "g") { Store.settings { copy(carbsGoal = it) } }; Line()
    NumberRow("Fat", settings.fatGoal, "g") { Store.settings { copy(fatGoal = it) } }
    val sum = settings.proteinGoal * 4 + settings.carbsGoal * 4 + settings.fatGoal * 9
    Column(Modifier.padding(top = 10.dp), Arrangement.spacedBy(10.dp)) {
        if (abs(sum - settings.calorieGoal) > maxOf(50, settings.calorieGoal / 25)) {
            Note("Your protein, carbs and fat add up to ${big(sum)} Cals, not ${big(settings.calorieGoal)}.")
            FlatButton("Keep protein, fit carbs and fat", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { Store.settings { fitted() } }
        } else Note("Tap any number to set your own.")
        if (settings.calorieGoal < settings.body.lowest)
            T("That's under ${big(settings.body.lowest.roundToInt())} Cals a day. Eating that little is best done with a doctor's advice.", Type.foot)
    }
}

/** Protein stays as you set it, fat gets up to 28% and carbs the rest. */
fun AppSettings.fitted(): AppSettings {
    val left = maxOf(0.0, calorieGoal - proteinGoal * 4.0)
    val fat = (minOf(calorieGoal * 0.28, left) / 9).roundToInt()
    return copy(fatGoal = fat, carbsGoal = (maxOf(0.0, left - fat * 9) / 4).roundToInt())
}

@Composable
private fun AboutYou(settings: AppSettings, kg: Double, weigh: (Double) -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
    val theme = LocalTheme.current
    val body = settings.body
    val inKg = settings.weightInKg
    val inches = (body.cm / 2.54).roundToInt()
    fun set(new: BodyInfo) = Store.settings { copy(body = new) }
    fun tall(new: Int) = set(body.copy(cm = new.coerceIn(48, 95) * 2.54))
    SectionTitle("About you")
    Choices(listOf(BodyInfo.Sex.Male to "Male", BodyInfo.Sex.Female to "Female"), body.sex) { set(body.copy(sex = it)) }
    Column {
        Stepper("Age", "${body.age}", { set(body.copy(age = maxOf(18, body.age - 1))) }) { set(body.copy(age = minOf(90, body.age + 1))) }; Line()
        Stepper("Height", "${inches / 12} ft ${inches % 12} in", { tall(inches - 1) }) { tall(inches + 1) }; Line()
        Row(Modifier.heightIn(min = 52.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
            T("Weight", Type.headline, modifier = Modifier.weight(1f))
            Box(Modifier.width(76.dp).box(theme.surface, theme.outline, RoundedCornerShape(12.dp)).padding(8.dp, 7.dp), Alignment.Center) {
                NumberInput(if (inKg) kg else kg * BodyInfo.POUNDS_IN_KG, "Weight", { weigh(if (inKg) it else it / BodyInfo.POUNDS_IN_KG) }, Modifier.fillMaxWidth(), show = { num(it, 1) })
            }
            Box(Modifier.width(104.dp)) { Choices(listOf(false to "lb", true to "kg"), inKg) { Store.settings { copy(weightInKg = it) } } }
        }
    }
}

@Composable
private fun ActivityLevels(settings: AppSettings) = Column {
    val theme = LocalTheme.current
    SectionTitle("How active are you?")
    for (level in BodyInfo.Activity.entries) {
        val on = level == settings.body.activity
        val pick = { Store.settings { copy(body = body.copy(activity = level)) } }
        Row(Modifier.fillMaxWidth().semantics { selected = on }.tap(scale = 0.98f, action = pick).padding(vertical = 6.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { T(level.label, Type.headline); T(level.detail, Type.foot, theme.secondary) }
            Tick(on, level.label, pick)
        }
        if (level != BodyInfo.Activity.entries.last()) Line()
    }
    Note("Not sure? Pick the lower one, then adjust after a few weeks.", Modifier.padding(top = 6.dp))
}

@Composable
private fun Pace(settings: AppSettings) = Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
    val theme = LocalTheme.current
    val weekly = settings.body.weekly
    val inKg = settings.weightInKg
    val unit = if (inKg) BodyInfo.POUNDS_IN_KG else 1.0
    val aim = if (weekly < -0.04) Aiming.Lose else if (weekly > 0.04) Aiming.Gain else Aiming.Keep
    fun set(pounds: Double) = Store.settings { copy(body = body.copy(pace = pounds)) }
    SectionTitle("What do you want to do?")
    Choices(listOf(Aiming.Lose to "Lose weight", Aiming.Keep to "Stay the same", Aiming.Gain to "Gain weight"), aim) {
        val start = if (inKg) unit * 0.5 else 1.0
        if (it != aim) set(when (it) { Aiming.Lose -> -start; Aiming.Keep -> 0.0; Aiming.Gain -> start / 2 })
    }
    if (aim == Aiming.Keep) return@Column
    // 2 lb a week is 0.9 kg. Gaining stops at half of that.
    val slow = if (inKg) 0.1 else 0.25
    val most = if (aim == Aiming.Gain) BodyInfo.FASTEST_GAIN else BodyInfo.FASTEST_LOSS
    val fast = if (inKg) floor(most / unit * 10 + 1e-6) / 10 else most
    val name = if (inKg) "kg" else "lb"
    T(paceText(weekly, inKg), Type.section)
    val stops = (fast / slow).roundToInt()
    Slider(
        (abs(weekly) / unit).coerceIn(slow, fast).toFloat(),
        { new -> val v = (new / slow).roundToInt() * slow * unit; set(if (aim == Aiming.Gain) v else -v) },
        Modifier.semantics { contentDescription = "Pace"; stateDescription = paceText(weekly, inKg) },
        valueRange = slow.toFloat()..fast.toFloat(), steps = stops - 2,
        colors = (if (theme.isDark) theme.action else theme.ink).let { SliderDefaults.colors(thumbColor = it, activeTrackColor = it, inactiveTrackColor = theme.divider, activeTickColor = it, inactiveTickColor = theme.secondary) },
    )
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { Note("${num(slow)} $name"); Note("${num(fast)} $name") }
    if (aim == Aiming.Lose) Note("1 to 2 lb (about 0.5 to 0.9 kg) a week is the range the CDC suggests. Slower is easier to keep up.")
}

@Composable
private fun Suggestion(settings: AppSettings, kg: Double) = Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
    val body = settings.body
    val plan = body.goals(kg)
    val using = plan.calories == settings.calorieGoal && plan.protein == settings.proteinGoal && plan.carbs == settings.carbsGoal && plan.fat == settings.fatGoal
    Card { Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        T("Suggested for you", Type.sub)
        T("${big(plan.calories)} Cals a day", Type.big)
        T("${plan.protein} g protein, ${plan.carbs} g carbs, ${plan.fat} g fat")
        if (body.weekly < 0 && body.realPace(kg) > body.weekly + 0.05)
            T("Trackr doesn't suggest less than ${big(body.lowest.roundToInt())} Cals, so expect about: ${paceText(minOf(0.0, body.realPace(kg)), settings.weightInKg).lowercase()}.", Type.foot)
    } }
    FlatButton(if (using) "Using these goals" else "Use these goals", Modifier.fillMaxWidth(), enabled = !using) {
        Store.change { copy(settings = this.settings.copy(calorieGoal = plan.calories, proteinGoal = plan.protein, carbsGoal = plan.carbs, fatGoal = plan.fat)).logWeight(kg, Store.today) }
    }
}
