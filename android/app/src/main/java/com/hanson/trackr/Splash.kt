package com.hanson.trackr

import android.provider.Settings
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.PI
import kotlin.math.pow
import kotlin.math.sin

/** True once the opening has played. Lives as long as the app does, so coming back to it doesn't replay it. */
private var played by mutableStateOf(false)

/** The app icon drawing itself, then its name, then the app fades in. The same as on the iPhone. */
@Composable
fun Splash() {
    if (played) return
    val context = LocalContext.current
    val still = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    var time by remember { mutableDoubleStateOf(if (still) SplashFrame.SETTLED else 0.0) }
    LaunchedEffect(Unit) {
        val start = withFrameNanos { it }
        do {
            val seconds = withFrameNanos { it - start } / 1e9
            // Without motion, the finished logo just shows for a moment and fades.
            time = if (still) SplashFrame.SETTLED + maxOf(0.0, seconds - 0.5) else seconds / SplashFrame.PACE
        } while (time < SplashFrame.LENGTH)
        played = true
    }
    val measurer = rememberTextMeasurer()
    val name = remember { measurer.measure("Trackr.", TextStyle(fontFamily = Inter, fontSize = 34.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.8).sp)) }
    Canvas(Modifier.fillMaxSize().graphicsLayer { alpha = 1 - SplashFrame(time).fade }) {
        with(SplashFrame(time)) { draw(name) }
    }
}

/** One moment of the animation, worked out from the time alone. Sizes are the icon's own, out of 1024. */
class SplashFrame(private val time: Double) {
    companion object {
        /** Real seconds for each second below. Higher is slower. */
        const val PACE = 1.35
        const val LENGTH = 1.95
        const val SETTLED = 1.4
        private val lilac = Color(0xFFC9B3FF)
        private val lemon = Color(0xFFD2FF52)
        private val ink = Color(0xFF211A33)
    }

    private fun part(from: Double, to: Double) = ((time - from) / (to - from)).coerceIn(0.0, 1.0)
    private fun easeOut(x: Double) = 1 - (1 - x).pow(3)
    private fun easeInOut(x: Double) = if (x < 0.5) 4 * x * x * x else 1 - (-2 * x + 2).pow(3) / 2

    private val ring get() = easeInOut(part(0.05, 0.55)).toFloat()
    private val fill get() = easeOut(part(0.40, 0.68)).toFloat()
    private val check get() = easeOut(part(0.60, 0.84)).toFloat()
    private val scale get() = (1 + 0.08 * sin(PI * part(0.74, 0.98))).toFloat()
    private val name get() = easeOut(part(0.88, 1.24)).toFloat()
    val fade get() = easeInOut(part(1.60, 1.95)).toFloat()

    fun DrawScope.draw(word: TextLayoutResult) {
        drawRect(lilac)
        // The logo starts in the middle and moves up a little to make room for the name.
        val middle = size.height / 2 - 29.dp.toPx() * name
        if (name > 0) clipRect(top = middle + 52.dp.toPx()) {
            val y = middle + (30.dp.toPx() + 58.dp.toPx() * name)
            drawText(word, ink, Offset((size.width - word.size.width) / 2, y - word.size.height / 2), alpha = minOf(1f, name * 1.5f))
        }
        val unit = 104.dp.toPx() / 624 * scale
        withTransform({ translate(size.width / 2, middle); scale(unit, unit, Offset.Zero) }) {
            if (fill > 0) drawCircle(lemon, 290 * fill, Offset.Zero)
            if (ring > 0) drawArc(ink, -90f, 360 * ring, false, Offset(-290f, -290f), Size(580f, 580f), style = Stroke(44f, cap = StrokeCap.Round))
            if (check > 0) {
                val whole = Path().apply { moveTo(-120f, 12f); lineTo(-36f, 96f); lineTo(128f, -94f) }
                val measure = PathMeasure().apply { setPath(whole, false) }
                val drawn = Path().also { measure.getSegment(0f, measure.length * check, it, true) }
                drawPath(drawn, ink, style = Stroke(60f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
        }
    }
}
