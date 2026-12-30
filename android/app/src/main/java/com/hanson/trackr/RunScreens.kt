package com.hanson.trackr

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.delay
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.geometry.LatLngBounds
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapLibreMapOptions
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.Property
import org.maplibre.android.style.layers.PropertyFactory.*
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.Feature
import org.maplibre.geojson.FeatureCollection
import org.maplibre.geojson.LineString
import org.maplibre.geojson.MultiLineString
import org.maplibre.geojson.Point
import java.time.format.DateTimeFormatter
import java.util.Locale

/** The second side of the Workouts page. */
@Composable
fun RunsTab() {
    val theme = LocalTheme.current
    val context = LocalContext.current
    val miles = Store.data.settings.miles
    val runs = Store.data.runs.sortedByDescending { it.start }
    val saved = remember { context.getSharedPreferences("run", 0) }
    var kind by remember { mutableStateOf(if (saved.getBoolean("walk", false)) RunKind.Walk else RunKind.Run) }
    var treadmill by remember { mutableStateOf(saved.getBoolean("treadmill", false)) }
    var open by remember { mutableStateOf<RunLog?>(null) }
    var all by remember { mutableStateOf(false) }
    var refused by remember { mutableStateOf(false) }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        refused = RunEngine.missing(context, treadmill).isNotEmpty()
        if (!refused) RunEngine.begin(kind, treadmill)
    }
    fun start() {
        saved.edit().putBoolean("walk", kind == RunKind.Walk).putBoolean("treadmill", treadmill).apply()
        val want = listOfNotNull(Manifest.permission.ACTIVITY_RECOGNITION, if (treadmill) null else Manifest.permission.ACCESS_FINE_LOCATION, if (treadmill) null else Manifest.permission.ACCESS_COARSE_LOCATION,
            if (Build.VERSION.SDK_INT >= 33) Manifest.permission.POST_NOTIFICATIONS else null)
            .filter { androidx.core.content.ContextCompat.checkSelfPermission(context, it) != android.content.pm.PackageManager.PERMISSION_GRANTED }
        if (want.isEmpty()) RunEngine.begin(kind, treadmill) else ask.launch(want.toTypedArray())
    }

    val live = RunEngine.live
    if (live != null) Card {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            T(if (live.isPaused) "Paused" else "In progress", Type.subMedium); T(live.kind.label, Type.big); T("${Runs.distance(live.meters, miles)} ${Runs.unit(miles)}")
        }
        FlatButton("Open", Modifier.fillMaxWidth(), live.kind.icon) { RunEngine.showing = true }
    } else Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Choices(RunKind.entries.map { it to it.label }, kind) { kind = it }
        Choices(listOf(false to "Outside", true to "Treadmill"), treadmill) { treadmill = it; refused = false }
        FlatButton(if (kind == RunKind.Run) "Start run" else "Start walk", Modifier.fillMaxWidth().padding(top = 4.dp), kind.icon, height = 50.dp) { start() }
        if (refused) {
            Note(if (treadmill) "Trackr needs Physical activity to count your steps on a treadmill. You can allow it in your phone's settings." else "Trackr needs your precise location to measure a run. You can allow it in your phone's settings.")
            FlatButton("Open settings", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))) }
        } else if (treadmill) Note("Keep the phone on you, not on the treadmill. Your steps are what it counts.")
    }

    val days = (6L downTo 0L).map { Store.date.minusDays(it) }.map { day -> day to runs.filter { it.day == Day.key(day) }.sumOf { it.meters } }
    val total = days.sumOf { it.second }
    WeekBars(days, 2000.0, { num(it / (if (miles) Runs.MILE else 1000.0), 1) }, { if (total == 0.0) null else "${Runs.distance(total, miles)} ${Runs.unit(miles)}" }) { "${Runs.distance(it, miles)} ${Runs.unit(miles)}" }

    Column {
        SectionTitle("Runs and walks", if (runs.isEmpty()) null else "${runs.size}")
        if (runs.isEmpty()) T("Your first one shows up here, with its map.", color = theme.secondary)
        val shown = if (all) runs else runs.take(10)
        for (log in shown) key(log.id) {
            Row(Modifier.fillMaxWidth().tap(scale = 0.98f) { open = log }.heightIn(min = 56.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                Icon(if (log.treadmill) "treadmill" else log.kind.icon, 26.dp, theme.listIcon)
                Column(Modifier.weight(1f)) { T(log.name, Type.headline); T(log.began.format(DateTimeFormatter.ofPattern("EEE, MMM d", Locale.US)), Type.foot, theme.secondary) }
                Column(horizontalAlignment = Alignment.End) {
                    T("${Runs.distance(log.meters, miles)} ${Runs.unit(miles)}", Type.headline)
                    T("${Runs.time(log.seconds)}, ${Runs.paceText(log.pace(miles))} /${Runs.unit(miles)}", Type.foot, theme.secondary)
                }
            }
            if (log != shown.last()) Line()
        }
        if (runs.size > shown.size) FlatButton("Show all ${runs.size}", Modifier.fillMaxWidth().padding(top = 8.dp), quiet = true, height = 42.dp) { all = true }
    }
    open?.let { log -> Sheet({ open = null }) { RunDetail(log) } }
}

// The map

object RouteLook {
    /** Lilac's deeper purple on white, so it shows on parks, roads and water. */
    val line = androidx.compose.ui.graphics.Color(0xFF6A3DE8)
    val start = androidx.compose.ui.graphics.Color(0xFFD2FF52)
    val ink = androidx.compose.ui.graphics.Color(0xFF211A33)
    fun style(dark: Boolean) = "https://tiles.openfreemap.org/styles/" + if (dark) "dark" else "liberty"
}

@SuppressLint("ClickableViewAccessibility")
@Composable
fun RouteMap(points: List<RoutePoint>, modifier: Modifier, /** Follows you, instead of showing the finished line. */ following: Boolean = false) {
    val context = LocalContext.current
    val dark = LocalTheme.current.isDark
    var map by remember { mutableStateOf<MapLibreMap?>(null) }
    var style by remember { mutableStateOf<Style?>(null) }
    val view = remember {
        MapLibre.getInstance(context)
        MapView(context, MapLibreMapOptions.createFromAttributes(context).textureMode(true)).apply {
            onCreate(Bundle()); onStart(); onResume()
            // Moving the map shouldn't scroll the page.
            setOnTouchListener { v, _ -> v.parent?.requestDisallowInterceptTouchEvent(true); false }
            getMapAsync { m ->
                map = m
                m.uiSettings.isRotateGesturesEnabled = false; m.uiSettings.isTiltGesturesEnabled = false
                m.setStyle(RouteLook.style(dark)) { s ->
                    s.addSource(GeoJsonSource("route")); s.addSource(GeoJsonSource("ends"))
                    for ((id, color, width) in listOf(Triple("under", android.graphics.Color.WHITE, 8f), Triple("line", RouteLook.line.toArgb(), 5f)))
                        s.addLayer(LineLayer(id, "route").withProperties(lineColor(color), lineWidth(width), lineCap(Property.LINE_CAP_ROUND), lineJoin(Property.LINE_JOIN_ROUND)))
                    s.addLayer(CircleLayer("dots", "ends").withProperties(circleRadius(6f), circleColor(org.maplibre.android.style.expressions.Expression.get("color")), circleStrokeColor(android.graphics.Color.WHITE), circleStrokeWidth(3f)))
                    style = s
                }
            }
        }
    }
    DisposableEffect(Unit) { onDispose { view.onPause(); view.onStop(); view.onDestroy() } }
    LaunchedEffect(style, points.size) {
        val s = style ?: return@LaunchedEffect
        if (points.isEmpty()) return@LaunchedEffect
        fun at(p: RoutePoint) = Point.fromLngLat(p.lon, p.lat)
        fun dot(p: RoutePoint, color: androidx.compose.ui.graphics.Color) = Feature.fromGeometry(at(p)).apply { addStringProperty("color", "#%06X".format(color.toArgb() and 0xFFFFFF)) }
        s.getSourceAs<GeoJsonSource>("route")?.setGeoJson(MultiLineString.fromLineStrings(Runs.parts(points).map { part -> LineString.fromLngLats(part.map(::at)) }))
        s.getSourceAs<GeoJsonSource>("ends")?.setGeoJson(FeatureCollection.fromFeatures(listOf(dot(points.first(), RouteLook.start), dot(points.last(), if (following) RouteLook.line else RouteLook.ink))))
        val m = map ?: return@LaunchedEffect
        if (following) m.animateCamera(CameraUpdateFactory.newLatLngZoom(LatLng(points.last().lat, points.last().lon), 15.5), 800)
        else {
            val box = LatLngBounds.Builder().includes(points.map { LatLng(it.lat, it.lon) }).build()
            val edge = (36 * context.resources.displayMetrics.density).toInt()
            if (box.latitudeSpan < 0.002 && box.longitudeSpan < 0.002) m.moveCamera(CameraUpdateFactory.newLatLngZoom(box.center, 15.5)) else m.moveCamera(CameraUpdateFactory.newLatLngBounds(box, edge))
        }
    }
    AndroidView({ view }, modifier)
}

// While it's going

@Composable
fun RunScreen() {
    val done = RunEngine.finished
    // The last one stays on screen while the page slides away.
    var last by remember { mutableStateOf<LiveRun?>(null) }
    RunEngine.live?.let { last = it }
    if (done != null) CompositionLocalProvider(LocalClose provides { RunEngine.close() }) { Box(Modifier.statusBarsPadding()) { RunDetail(done) } }
    else last?.let { Going(it) }
}

@Composable
private fun Going(run: LiveRun) {
    val theme = LocalTheme.current
    val miles = Store.data.settings.miles
    var now by remember { mutableDoubleStateOf(Moment.now()) }
    var ending by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { while (true) { now = Moment.now(); delay(500) } }
    val seconds = run.seconds(maxOf(now, run.parts.last().from))
    Column(Modifier.fillMaxSize().systemBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
        Row(Modifier.padding(14.dp, 8.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton("down", "Close, keeps it going") { RunEngine.showing = false }
            Box(Modifier.weight(1f), Alignment.Center) { T(if (run.isPaused) "Paused" else run.kind.label, Type.headline) }
            Spacer(Modifier.size(44.dp))
        }
        Box(Modifier.weight(1f).fillMaxWidth(), if (run.treadmill) Alignment.Center else Alignment.TopCenter) {
            if (run.treadmill) Icon("treadmill", 96.dp, theme.listIcon) else RouteMap(run.points, Modifier.fillMaxSize(), following = true)
            val text = if (run.isPaused) null else when (RunEngine.signal) {
                Signal.Good -> null
                Signal.Searching -> "Finding you. It helps to be outside, away from tall buildings."
                Signal.Weak -> "The GPS signal is weak here, so the distance may lag."
                Signal.Off -> "Location is off on this phone. Turn it on to measure your distance."
                Signal.NoSteps -> "This phone can't count steps for Trackr, so type in the treadmill's distance at the end."
            }
            if (text != null) Box(Modifier.align(Alignment.TopCenter).padding(14.dp).box(theme.surface, theme.outline, RoundedCornerShape(18.dp)).padding(14.dp)) { T(text, Type.sub, theme.ink, align = TextAlign.Center) }
        }
        T(Runs.distance(run.meters, miles), Type.big.copy(fontSize = 64.sp, lineHeight = 72.sp), modifier = Modifier.padding(top = 18.dp))
        T(if (miles) "miles" else "kilometres", color = theme.secondary)
        Row(Modifier.padding(20.dp, 16.dp, 20.dp, 0.dp)) {
            @Composable fun number(value: String, name: String) = Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) { T(value, Type.title, lines = 1); T(name, Type.foot, theme.secondary) }
            number(Runs.time(seconds), "Time"); number(Runs.paceText(Runs.pace(run.meters, seconds, miles)), "Pace /${Runs.unit(miles)}"); number(big(run.steps), "Steps")
        }
        Row(Modifier.padding(20.dp), Arrangement.spacedBy(12.dp)) {
            FlatButton(if (run.isPaused) "Resume" else "Pause", Modifier.weight(1f), if (run.isPaused) "play" else "pause", quiet = !run.isPaused, height = 54.dp) { RunEngine.toggle() }
            FlatButton("Finish", Modifier.weight(1f), "flag", quiet = run.isPaused, height = 54.dp) { ending = true }
        }
    }
    if (ending) Ending(run, { ending = false })
}

@Composable
private fun Ending(run: LiveRun, close: () -> Unit) {
    val theme = LocalTheme.current
    androidx.compose.ui.window.Dialog(close) {
        Column(Modifier.box(if (theme.isDark) theme.card else theme.background, theme.outline, RoundedCornerShape(28.dp)).padding(20.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
            T("Finish this ${run.kind.label.lowercase()}?", Type.section, modifier = Modifier.padding(bottom = 6.dp))
            FlatButton("Finish and save", Modifier.fillMaxWidth()) { close(); RunEngine.finish() }
            FlatButton("Keep going", Modifier.fillMaxWidth(), quiet = true, action = close)
            FlatButton("Discard", Modifier.fillMaxWidth(), quiet = true) { close(); RunEngine.discard() }
        }
    }
}

// Afterwards

@Composable
fun RunDetail(log: RunLog) {
    val theme = LocalTheme.current
    val context = LocalContext.current
    val close = LocalClose.current
    val focus = LocalFocusManager.current
    // The saved one, so a corrected distance shows right away.
    val now = Store.data.runs.firstOrNull { it.id == log.id } ?: log
    val miles = Store.data.settings.miles
    val points = remember { if (log.treadmill) emptyList() else Routes.load(context, log.id) }
    var sharing by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var said by remember { mutableDoubleStateOf(0.0) }
    var fixed by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        SheetTop(now.name)
        Column(Modifier.scrolls().imePadding().navigationBarsPadding().padding(20.dp), Arrangement.spacedBy(24.dp)) {
            if (points.size > 1) RouteMap(points, Modifier.fillMaxWidth().height(280.dp).clip(RoundedCornerShape(22.dp)).border(outlineWidth, theme.outline, RoundedCornerShape(22.dp)))
            Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
                Column {
                    T("${Runs.distance(now.meters, miles)} ${Runs.unit(miles)}", Type.big.copy(fontSize = 38.sp, lineHeight = 44.sp))
                    T(now.began.format(DateTimeFormatter.ofPattern("EEEE, MMM d 'at' ", Locale.US)) + timeText(now.began.hour * 60 + now.began.minute), color = theme.secondary)
                }
                Row {
                    @Composable fun number(value: String, name: String) = Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { T(value, Type.section, lines = 1); T(name, Type.foot, theme.secondary) }
                    number(Runs.time(now.seconds), "Time"); number(Runs.paceText(now.pace(miles)), "Pace /${Runs.unit(miles)}"); number(big(now.steps), "Steps"); number(big(now.calories), "Cals")
                }
                if (Store.data.weights.isEmpty()) Note("Calories are worked out for 75 kg. Add your weight on Nutrition to make them yours.")
            }
            if (now.treadmill) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                T("What did the treadmill say?", Type.headline)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.width(96.dp).box(theme.surface, theme.outline, RoundedCornerShape(12.dp)).padding(8.dp, 9.dp), Alignment.Center) { NumberInput(said, "Treadmill distance", { said = it }, Modifier.fillMaxWidth()) }
                    T(Runs.unit(miles), color = theme.secondary)
                    FlatButton("Use this", Modifier.weight(1f), quiet = true, height = 40.dp, enabled = said > 0) { focus.clearFocus(); RunEngine.correct(now, said * (if (miles) Runs.MILE else 1000.0)); fixed = true }
                }
                Note(if (fixed) "Fixed, and the next one will start from your stride." else "Your phone guessed this from your steps. Typing the real distance fixes it, and makes the next guess closer.")
            }
            FlatButton("Share", Modifier.fillMaxWidth(), "share") { sharing = true }
            Splits(now, miles)
            FlatButton("Delete this ${now.kind.label.lowercase()}", Modifier.fillMaxWidth(), quiet = true, height = 44.dp) { deleting = true }
        }
    }
    if (sharing) Sheet({ sharing = false }) { RunShare(now, points) }
    if (deleting) Ask("Delete this ${now.kind.label.lowercase()}?", "Its map goes too.", "Delete", { deleting = false }) { close(); RunEngine.delete(now) }
}

@Composable
private fun Splits(log: RunLog, miles: Boolean) {
    val theme = LocalTheme.current
    val unit = if (miles) Runs.MILE else 1000.0
    val list = log.splits(miles)
    if (list.isEmpty()) return
    val paces = list.map { it.seconds / it.meters * unit }
    val slow = paces.max()
    Column {
        SectionTitle("Splits", "per ${Runs.unit(miles)}")
        list.forEachIndexed { i, split ->
            Row(Modifier.heightIn(min = 36.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                T(if (split.meters >= unit - 1) "${split.number}" else Runs.distance(split.meters, miles), Type.headline, modifier = Modifier.width(44.dp))
                // The longer the bar, the faster it was.
                Box(Modifier.weight(1f)) { Box(Modifier.fillMaxWidth((0.55 * slow / maxOf(1.0, paces[i])).coerceIn(0.08, 1.0).toFloat()).height(18.dp).box(theme.highlight, if (theme.isDark) theme.highlight else theme.outline, CircleShape)) }
                T(Runs.paceText(paces[i]), Type.headline, modifier = Modifier.width(56.dp), align = TextAlign.End)
            }
        }
    }
}
