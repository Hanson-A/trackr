package com.hanson.trackr

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.core.content.res.ResourcesCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.Style
import org.maplibre.android.snapshotter.MapSnapshotter
import java.io.File
import kotlin.coroutines.resume
import kotlin.math.PI
import kotlin.math.ln
import kotlin.math.log2
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** The square picture you share, drawn 1080 across. The preview is the same drawing, smaller. */
class RunCard(private val context: Context, private val log: RunLog, private val miles: Boolean) {
    companion object { const val SIDE = 1080f }
    private val bold: Typeface = ResourcesCompat.getFont(context, R.font.inter_bold)!!
    private val semi: Typeface = ResourcesCompat.getFont(context, R.font.inter_semibold)!!

    fun draw(canvas: Canvas, picture: Bitmap?, isMap: Boolean, calories: Boolean, zoom: Float, shift: Offset) {
        val smooth = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
        canvas.save()
        canvas.clipRect(0f, 0f, SIDE, SIDE)
        canvas.drawColor(0xFF2A2733.toInt())
        if (picture != null) {
            val k = SIDE / min(picture.width, picture.height) * if (isMap) 1f else zoom
            val w = picture.width * k; val h = picture.height * k
            val x = (SIDE - w) / 2 + if (isMap) 0f else shift.x; val y = (SIDE - h) / 2 + if (isMap) 0f else shift.y
            canvas.drawBitmap(picture, null, RectF(x, y, x + w, y + h), smooth)
        }
        // Dark enough at the bottom to read white on anything.
        val fade = Paint().apply {
            shader = LinearGradient(0f, SIDE * 0.45f, 0f, SIDE, intArrayOf(0, android.graphics.Color.argb(if (isMap) 189 else 128, 0, 0, 0), android.graphics.Color.argb(199, 0, 0, 0)), floatArrayOf(0f, 0.6f, 1f), Shader.TileMode.CLAMP)
        }
        canvas.drawRect(0f, SIDE * 0.45f, SIDE, SIDE, fade)
        val lift = if (isMap) 44f else 0f
        number(canvas, 0, R.drawable.icon_route, Runs.distance(log.meters, miles), if (miles) "DISTANCE (MI)" else "DISTANCE (KM)", lift)
        number(canvas, 1, R.drawable.icon_timer, Runs.time(log.seconds), "TIME", lift)
        if (calories) number(canvas, 2, R.drawable.icon_fire, big(log.calories), "CALORIES", lift)
        else number(canvas, 2, R.drawable.icon_gauge, Runs.paceText(log.pace(miles)), if (miles) "PACE (MIN/MI)" else "PACE (MIN/KM)", lift)
        if (isMap) text(canvas, "OpenFreeMap  © OpenMapTiles  Data from OpenStreetMap", SIDE / 2, SIDE - 22f, 21f, semi, Paint.Align.CENTER, 0xE6FFFFFF.toInt())
        logo(canvas, isMap)
        canvas.restore()
    }

    private fun text(canvas: Canvas, text: String, x: Float, y: Float, size: Float, face: Typeface, align: Paint.Align, color: Int = android.graphics.Color.WHITE, squeeze: Float = 1f, most: Float = SIDE, shadow: Boolean = false) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize = size; typeface = face; textAlign = align; this.color = color; textScaleX = squeeze; if (shadow) setShadowLayer(6f, 0f, 0f, 0x59000000) }
        val wide = paint.measureText(text)
        if (wide > most) paint.textSize = size * most / wide
        canvas.drawText(text, x, y, paint)
    }

    private fun number(canvas: Canvas, column: Int, icon: Int, value: String, name: String, lift: Float) {
        val x = 36f + (SIDE - 72f) / 3 * (column + 0.5f); val bottom = SIDE - 58f - lift
        ContextCompat.getDrawable(context, icon)!!.mutate().apply { setTint(android.graphics.Color.WHITE); setBounds((x - 31).toInt(), (bottom - 206).toInt(), (x + 31).toInt(), (bottom - 144).toInt()); draw(canvas) }
        text(canvas, value, x, bottom - 48, 92f, bold, Paint.Align.CENTER, squeeze = 0.84f, most = 310f, shadow = true)
        text(canvas, name, x, bottom, 28f, semi, Paint.Align.CENTER, most = 310f, shadow = true)
    }

    /** White on a photo. On the map it's a small lilac tag with the lemon tick. */
    private fun logo(canvas: Canvas, onMap: Boolean) {
        val ink = RouteLook.ink.toArgb(); val main = if (onMap) ink else android.graphics.Color.WHITE
        val label = Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize = 45f; typeface = bold; color = main; letterSpacing = -0.02f; if (!onMap) setShadowLayer(6f, 0f, 0f, 0x59000000) }
        val wide = 60f + 15f + label.measureText("Trackr")
        val right = SIDE - 42f - if (onMap) 27f else 0f; val left = right - wide; val middle = 42f + 45f
        if (onMap) {
            val tag = RectF(left - 27, middle - 45, right + 27, middle + 45)
            canvas.drawRoundRect(tag, 45f, 45f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFC9B3FF.toInt() })
            canvas.drawRoundRect(tag, 45f, 45f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ink; style = Paint.Style.STROKE; strokeWidth = 4.2f })
        }
        canvas.save()
        canvas.translate(left + 30, middle); canvas.scale(60f / 624, 60f / 624)
        fun line(width: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = main; style = Paint.Style.STROKE; strokeWidth = width; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND; if (!onMap) setShadowLayer(50f, 0f, 0f, 0x59000000) }
        if (onMap) canvas.drawCircle(0f, 0f, 290f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = RouteLook.start.toArgb() })
        canvas.drawCircle(0f, 0f, 290f, line(if (onMap) 44f else 56f))
        canvas.drawPath(Path().apply { moveTo(-120f, 12f); lineTo(-36f, 96f); lineTo(128f, -94f) }, line(if (onMap) 60f else 68f))
        canvas.restore()
        canvas.drawText("Trackr", left + 75, middle + 16, label)
    }
}

/** A picture of the map with the route on it. */
object MapPicture {
    private const val SIZE = 360
    private const val DENSITY = 3f
    /** MapLibre prints its own credit at the very bottom, where the numbers would cover it. That strip is cut off, and the card has the full credit instead. */
    private const val STRIP = 40
    /** Web Mercator, from 0 to 1 across the world. */
    private fun x(lon: Double) = (lon + 180) / 360
    private fun y(lat: Double) = sin(lat * PI / 180).let { 0.5 - ln((1 + it) / (1 - it)) / (4 * PI) }
    private fun lat(y: Double) = Math.toDegrees(2 * Math.atan(Math.exp((0.5 - y) * 2 * PI)) - PI / 2)

    /** Null when the map can't be fetched. [covered] is the share at the bottom that the numbers sit on. */
    suspend fun make(context: Context, all: List<RoutePoint>, hide: Boolean, covered: Double = 0.3): Bitmap? {
        val line = if (hide) Runs.hidingEnds(all) else all
        val area = line.ifEmpty { all }
        val left = area.minOf { x(it.lon) }; val right = area.maxOf { x(it.lon) }; val top = area.minOf { y(it.lat) }; val bottom = area.maxOf { y(it.lat) }
        // 500 metres at least, with some room around the line.
        val least = 500 / (40_075_017 * Math.cos(Math.toRadians(area.first().lat)))
        val side = max(least, max(right - left, bottom - top)) * 1.35
        val whole = side / (1 - covered)
        val midX = (left + right) / 2; val midY = (top + bottom) / 2 - side / 2 + whole / 2
        // MapLibre's world is 512 points across at zoom 0.
        val zoom = log2(SIZE / (whole * 512))
        val map = shoot(context, LatLng(lat(midY + STRIP / 2.0 / SIZE * whole), midX * 360 - 180), zoom) ?: return null
        val out = Bitmap.createBitmap(map, 0, 0, map.width, minOf(map.width, map.height)).copy(Bitmap.Config.ARGB_8888, true)
        val canvas = Canvas(out); val scale = out.width / whole
        fun px(p: RoutePoint) = ((x(p.lon) - midX) * scale + out.width / 2.0).toFloat() to ((y(p.lat) - midY) * scale + out.height / 2.0).toFloat()
        for ((color, width) in listOf(android.graphics.Color.WHITE to 24f, RouteLook.line.toArgb() to 15f)) {
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color; style = Paint.Style.STROKE; strokeWidth = width; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND }
            for (part in Runs.parts(line)) canvas.drawPath(Path().apply { part.forEachIndexed { i, p -> val (a, b) = px(p); if (i == 0) moveTo(a, b) else lineTo(a, b) } }, paint)
        }
        if (!hide) for ((p, color) in listOf(all.first() to RouteLook.start, all.last() to RouteLook.ink)) {
            val (a, b) = px(p); val fill = Paint(Paint.ANTI_ALIAS_FLAG)
            canvas.drawCircle(a, b, 27f, fill.apply { this.color = android.graphics.Color.WHITE }); canvas.drawCircle(a, b, 18f, fill.apply { this.color = color.toArgb() })
        }
        return out
    }

    private suspend fun shoot(context: Context, center: LatLng, zoom: Double): Bitmap? = suspendCancellableCoroutine { done ->
        MapLibre.getInstance(context)
        val camera = CameraPosition.Builder().target(center).zoom(zoom).build()
        val options = MapSnapshotter.Options(SIZE, SIZE + STRIP).withPixelRatio(DENSITY).withCameraPosition(camera).withLogo(false).withStyleBuilder(Style.Builder().fromUri(RouteLook.style(false)))
        val shooter = MapSnapshotter(context, options)
        shooter.start({ if (done.isActive) done.resume(it.bitmap) }, { if (done.isActive) done.resume(null) })
        done.invokeOnCancellation { android.os.Handler(android.os.Looper.getMainLooper()).post { shooter.cancel() } }
    }
}

@Composable
fun RunShare(log: RunLog, points: List<RoutePoint>) {
    val theme = LocalTheme.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val hasMap = points.size > 1
    val saved = remember { context.getSharedPreferences("run", 0) }
    var onMap by remember { mutableStateOf(hasMap) }
    var calories by remember { mutableStateOf(false) }
    var hide by remember { mutableStateOf(saved.getBoolean("hideEnds", true)) }
    var map by remember { mutableStateOf<Bitmap?>(null) }
    var failed by remember { mutableStateOf(false) }
    var photo by remember { mutableStateOf<Bitmap?>(null) }
    var zoom by remember { mutableFloatStateOf(1f) }
    var shift by remember { mutableStateOf(Offset.Zero) }
    val card = remember(log, Store.data.settings.miles) { RunCard(context, log, Store.data.settings.miles) }
    LaunchedEffect(hide) { if (hasMap) { failed = false; val new = MapPicture.make(context, points, hide); if (new != null) map = new else failed = true } }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) scope.launch { photo = withContext(Dispatchers.IO) { Pictures.decode(context, uri, 2200) }; zoom = 1f; shift = Offset.Zero }
    }
    /** Never past the edge of the photo. */
    fun held(wanted: Offset): Offset {
        val now = photo ?: return Offset.Zero
        val k = RunCard.SIDE / min(now.width, now.height) * zoom
        val x = max(0f, (now.width * k - RunCard.SIDE) / 2); val y = max(0f, (now.height * k - RunCard.SIDE) / 2)
        return Offset(wanted.x.coerceIn(-x, x), wanted.y.coerceIn(-y, y))
    }
    val picture = if (onMap) map else photo
    fun send() = scope.launch {
        val uri = withContext(Dispatchers.IO) {
            val out = Bitmap.createBitmap(1080, 1080, Bitmap.Config.ARGB_8888)
            card.draw(Canvas(out), picture, onMap, calories, zoom, shift)
            val file = File(File(context.cacheDir, "shared").apply { mkdirs() }, "Trackr ${log.kind.label.lowercase()} ${log.day}.jpg")
            file.outputStream().use { out.compress(Bitmap.CompressFormat.JPEG, 94, it) }
            FileProvider.getUriForFile(context, "com.hanson.trackr.files", file)
        }
        val intent = Intent(Intent.ACTION_SEND).setType("image/jpeg").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        intent.clipData = android.content.ClipData.newRawUri("Trackr", uri)
        context.startActivity(Intent.createChooser(intent, "Share picture"))
    }

    Column(Modifier.fillMaxSize()) {
        SheetTop("Share")
        Column(Modifier.scrolls().navigationBarsPadding().padding(20.dp), Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally) {
            if (hasMap) Choices(listOf(true to "Route map", false to "My photo"), onMap) { onMap = it }
            Box(Modifier.fillMaxWidth().aspectRatio(1f).clip(RoundedCornerShape(22.dp)).border(outlineWidth, theme.outline, RoundedCornerShape(22.dp)), Alignment.Center) {
                val moves = if (!onMap && photo != null) Modifier.pointerInput(photo) {
                    detectTransformGestures { _, pan, by, _ -> zoom = (zoom * by).coerceIn(1f, 4f); shift = held(shift + pan * (RunCard.SIDE / size.width)) }
                } else Modifier
                androidx.compose.foundation.Canvas(Modifier.fillMaxSize().semantics { contentDescription = "Preview of the picture" }.then(moves)) {
                    drawIntoCanvas { c ->
                        c.nativeCanvas.save(); c.nativeCanvas.scale(size.width / RunCard.SIDE, size.width / RunCard.SIDE)
                        card.draw(c.nativeCanvas, picture, onMap, calories, zoom, shift)
                        c.nativeCanvas.restore()
                    }
                }
                if (picture == null) T(if (!onMap) "Your photo goes here" else if (failed) "The map needs the internet." else "Getting the map", Type.sub, Color.White, Modifier.padding(bottom = 60.dp))
            }
            if (!onMap) {
                FlatButton(if (photo == null) "Choose a photo" else "Change photo", Modifier.fillMaxWidth(), "photo", quiet = photo != null, height = 44.dp) { pick.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
                if (photo != null) Note("Drag or pinch the photo to move it.")
            }
            Choices(listOf(false to "Pace", true to "Calories"), calories) { calories = it }
            if (onMap) Column {
                Toggle("Hide where it starts and ends", hide) { hide = it; saved.edit().putBoolean("hideEnds", it).apply() }
                Note("Leaves about 200 m off each end, so the picture doesn't show where you live.")
            }
            if (picture != null) FlatButton("Share picture", Modifier.fillMaxWidth(), "share") { send() }
        }
    }
}
