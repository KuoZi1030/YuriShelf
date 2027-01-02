package io.github.kuozi1030.yurishelf.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

enum class YuriAppearanceMode(val rawValue: String, val displayName: String, val subtitle: String) {
    DARK("dark", "深色", "經典深暖炭灰"),
    LIGHT("light", "淺色", "溫潤奶油書房"),
    SYSTEM("system", "自動", "跟隨系統外觀");

    companion object {
        fun fromRaw(raw: String?): YuriAppearanceMode =
            entries.firstOrNull { it.rawValue == raw } ?: DARK
    }
}

enum class YuriSurfaceMood(
    val rawValue: String,
    val displayName: String,
    val subtitle: String,
    val darkBg: Long,
    val darkSurface: Long,
    val darkElevated: Long,
    val darkBorder: Long,
    val lightBg: Long,
    val lightSurface: Long,
    val lightElevated: Long,
    val lightBorder: Long
) {
    WARM("warm", "溫潤書房", "暖炭灰／奶油紙", 0xFF141211, 0xFF1E1B19, 0xFF292522, 0xFF36302C, 0xFFF7F2EB, 0xFFFFFFFF, 0xFFEFE8DE, 0xFFE2D8CC),
    PURE("pure", "極簡純粹", "純黑 OLED／純白", 0xFF000000, 0xFF141416, 0xFF202024, 0xFF2C2C30, 0xFFF8F8FA, 0xFFFFFFFF, 0xFFEEEEF2, 0xFFE1E1E7),
    MIDNIGHT("midnight", "靜謐暮色", "午夜藍黑／冷霧紙", 0xFF10141D, 0xFF181E2B, 0xFF22293A, 0xFF2E374B, 0xFFEFF3F8, 0xFFFCFDFE, 0xFFE3E9F1, 0xFFD2DBE7);

    companion object {
        fun fromRaw(raw: String?): YuriSurfaceMood =
            entries.firstOrNull { it.rawValue == raw } ?: WARM
    }
}

enum class YuriAccentTheme(
    val rawValue: String,
    val displayName: String,
    val darkHex: Long,
    val lightHex: Long
) {
    ROSE("rose", "玫瑰粉", 0xFFC98C9B, 0xFFB86F82),
    LAVENDER("lavender", "霧紫薰衣草", 0xFFA99AC9, 0xFF7E6EA8),
    SAGE("sage", "鼠尾草綠", 0xFF8EB39D, 0xFF5A886D),
    MILK_TEA("milkTea", "暖奶茶金", 0xFFC9A682, 0xFFA67B51),
    SLATE_BLUE("slateBlue", "海霧藍", 0xFF89A7C2, 0xFF52789A),
    TERRACOTTA("terracotta", "赤陶琥珀", 0xFFD18E78, 0xFFB5684F),
    CAMELLIA("camellia", "山茶梅紅", 0xFFC87A8E, 0xFFA84E68),
    GRAPHITE("graphite", "暮影銀灰", 0xFFABA9B2, 0xFF62606B);

    companion object {
        fun fromRaw(raw: String?): YuriAccentTheme =
            entries.firstOrNull { it.rawValue == raw } ?: ROSE
    }
}

@Immutable
data class YuriColors(
    val isDark: Boolean,
    val background: Color,
    val surface: Color,
    val elevated: Color,
    val border: Color,
    val textPrimary: Color,
    val textSecondary: Color,
    val accent: Color,
    val onAccent: Color,
    val danger: Color,
    val success: Color,
    val dockSurface: Color
)

val LocalYuriColors = staticCompositionLocalOf {
    YuriColors(
        isDark = true,
        background = Color(0xFF141211),
        surface = Color(0xFF1E1B19),
        elevated = Color(0xFF292522),
        border = Color(0xFF36302C),
        textPrimary = Color(0xFFF3EFEA),
        textSecondary = Color(0xFFA79E96),
        accent = Color(0xFFC98C9B),
        onAccent = Color(0xFF1A1214),
        danger = Color(0xFFD96B6B),
        success = Color(0xFF7CB891),
        dockSurface = Color(0xEB221E1C)
    )
}

@Composable
fun YuriShelfTheme(
    appearanceMode: YuriAppearanceMode = YuriAppearanceMode.DARK,
    surfaceMood: YuriSurfaceMood = YuriSurfaceMood.WARM,
    accentTheme: YuriAccentTheme = YuriAccentTheme.ROSE,
    content: @Composable () -> Unit
) {
    val isDark = when (appearanceMode) {
        YuriAppearanceMode.DARK -> true
        YuriAppearanceMode.LIGHT -> false
        YuriAppearanceMode.SYSTEM -> isSystemInDarkTheme()
    }

    val colors = if (isDark) {
        YuriColors(
            isDark = true,
            background = Color(surfaceMood.darkBg),
            surface = Color(surfaceMood.darkSurface),
            elevated = Color(surfaceMood.darkElevated),
            border = Color(surfaceMood.darkBorder),
            textPrimary = Color(0xFFF3EFEA),
            textSecondary = Color(0xFFA79E96),
            accent = Color(accentTheme.darkHex),
            onAccent = Color(0xFF1A1415),
            danger = Color(0xFFD96B6B),
            success = Color(0xFF7CB891),
            dockSurface = Color(surfaceMood.darkSurface).copy(alpha = 0.94f)
        )
    } else {
        YuriColors(
            isDark = false,
            background = Color(surfaceMood.lightBg),
            surface = Color(surfaceMood.lightSurface),
            elevated = Color(surfaceMood.lightElevated),
            border = Color(surfaceMood.lightBorder),
            textPrimary = Color(0xFF26201C),
            textSecondary = Color(0xFF766C64),
            accent = Color(accentTheme.lightHex),
            onAccent = Color(0xFFFFFFFF),
            danger = Color(0xFFC04B4B),
            success = Color(0xFF3F8458),
            dockSurface = Color(surfaceMood.lightSurface).copy(alpha = 0.95f)
        )
    }

    val m3Scheme = if (isDark) {
        darkColorScheme(
            primary = colors.accent,
            onPrimary = colors.onAccent,
            background = colors.background,
            surface = colors.surface,
            surfaceVariant = colors.elevated,
            onBackground = colors.textPrimary,
            onSurface = colors.textPrimary,
            onSurfaceVariant = colors.textSecondary,
            outline = colors.border,
            error = colors.danger
        )
    } else {
        lightColorScheme(
            primary = colors.accent,
            onPrimary = colors.onAccent,
            background = colors.background,
            surface = colors.surface,
            surfaceVariant = colors.elevated,
            onBackground = colors.textPrimary,
            onSurface = colors.textPrimary,
            onSurfaceVariant = colors.textSecondary,
            outline = colors.border,
            error = colors.danger
        )
    }

    CompositionLocalProvider(LocalYuriColors provides colors) {
        MaterialTheme(
            colorScheme = m3Scheme,
            content = content
        )
    }
}
