package com.hanson.trackr

import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

val outlineWidth = 1.4.dp

data class Theme(
    val background: Color, val surface: Color, val ink: Color, val secondary: Color, val divider: Color, val outline: Color,
    /** Buttons, progress, anything that's on. */
    val action: Color, val onAction: Color, val actionOutline: Color,
    val card: Color,
    /** The big card at the top of a screen. */
    val hero: Color, val onHero: Color,
    val highlight: Color, val onHighlight: Color,
    val listIcon: Color, val water: Color, val taken: Color, val notTaken: Color, val knob: Color, val quietButton: Color,
    val macros: List<Color>,
    val isDark: Boolean,
    /** No borders anywhere, just shapes. Only the icons are drawn with lines. */
    val flat: Boolean = false,
    /** A light theme whose big card is black. */
    val darkHero: Boolean = false,
    /** A big card that's grey rather than black, so its buttons are lighter. */
    val softHero: Boolean = false,
) {
    val doneFill get() = if (flat) taken else action
    val off get() = if (flat) notTaken else surface
    val accentText get() = if (isDark) action else ink
    val urgent get() = if (flat) Color(if (isDark) 0xFFFF5A52 else 0xFFDC2626) else accentText
    val heroOutline get() = if (isDark && hero != card) hero else outline
    val quietOutline get() = if (isDark) quietButton else outline

    /** How the theme looks inside the big card. */
    val insideHero: Theme
        get() {
            if (flat || darkHero) {
                val onBlack = if (flat) !isDark else true
                val surface = Color(if (!onBlack) 0xFFDADADE else if (softHero) 0xFF626268 else 0xFF3A3A3D)
                return copy(
                    action = if (flat) onHero else action, onAction = if (flat) hero else onAction,
                    surface = surface, divider = surface,
                    quietButton = Color(if (!onBlack) 0xFFE4E4E8 else if (softHero) 0xFF56565C else 0xFF2E2E31),
                    ink = onHero, secondary = Color(if (onBlack) 0xFFC4C4C8 else 0xFF55555A), isDark = onBlack,
                )
            }
            if (!isDark || hero == card) return this
            return copy(
                action = onHero, onAction = ink, actionOutline = onHero, quietButton = hero, outline = onHero,
                ink = onHero, secondary = onHero, isDark = false,
            )
        }

    companion object {
        fun of(id: ThemeID, dark: Boolean): Theme = when (id) {
            ThemeID.Lemon -> if (dark) Themes.dark else Themes.lemon
            ThemeID.Ember -> if (dark) Themes.ember else Themes.emberLight
            ThemeID.Cobalt -> if (dark) Themes.cobalt else Themes.cobaltLight
            ThemeID.Sunset -> if (dark) Themes.sunset else Themes.sunsetLight
            ThemeID.Mint -> if (dark) Themes.mint else Themes.mintLight
            ThemeID.Signal -> if (dark) Themes.signal else Themes.signalLight
            ThemeID.Mono -> if (dark) Themes.monoDark else Themes.mono
            ThemeID.Plain -> if (dark) Themes.plainDark else Themes.plain
            ThemeID.Gray -> if (dark) Themes.grayDark else Themes.gray
        }
    }
}

fun AppSettings.isDark(phone: Boolean) = if (matchPhone) phone else dark

val LocalTheme = staticCompositionLocalOf { Themes.lemon }
val Local24h = staticCompositionLocalOf { false }

val Inter = FontFamily(
    Font(R.font.inter_regular), Font(R.font.inter_medium, FontWeight.Medium),
    Font(R.font.inter_semibold, FontWeight.SemiBold), Font(R.font.inter_bold, FontWeight.Bold),
)

object Type {
    private fun of(size: Double, line: Double, weight: FontWeight, track: Double = 0.0) =
        TextStyle(fontFamily = Inter, fontSize = size.sp, lineHeight = line.sp, fontWeight = weight, letterSpacing = track.sp)
    val title = of(24.0, 29.0, FontWeight.Bold, -0.4)
    val big = of(26.0, 31.0, FontWeight.Bold, -0.5)
    val section = of(18.0, 23.0, FontWeight.Bold, -0.2)
    val headline = of(15.0, 20.0, FontWeight.SemiBold)
    val body = of(15.0, 20.0, FontWeight.Normal)
    val sub = of(13.0, 18.0, FontWeight.Normal)
    val subMedium = of(13.0, 18.0, FontWeight.Medium)
    val foot = of(12.0, 16.0, FontWeight.Normal)
    val tiny = of(10.0, 13.0, FontWeight.Medium)
}
