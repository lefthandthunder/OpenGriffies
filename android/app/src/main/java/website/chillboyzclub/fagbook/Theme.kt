package website.chillboyzclub.fagbook

import android.app.UiModeManager
import android.os.Build
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.path
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccountCircle
import coil.compose.AsyncImage
import kotlinx.coroutines.delay

private val LocalIncreasedContrast = staticCompositionLocalOf { false }

/** The desktop app's palette (static/index.html :root), as the iOS app uses. */
object CB {
    val background = Color(0xFF0B0B0B)
    val card = Color(0xFF171717)
    val line: Color
        @Composable get() = if (LocalIncreasedContrast.current) Color(0xFF8B8B8B) else Color(0xFF2A2A2A)
    val text = Color(0xFFF5F5F5)
    val muted: Color
        @Composable get() = if (LocalIncreasedContrast.current) Color(0xFFE0E0E0) else Color(0xFF9A9A9A)
    val blue = Color(0xFF87D9F5)
    val ink = Color(0xFF0B1A2E)
    val danger = Color(0xFFFF6B6B)
    val online = Color(0xFF3DDE6A)
    val onlineGlow = Color(0xFF8CFFAA)
    val sniffies = Color(0xFF3EC6FF)
    val grindr = Color(0xFFFF7A00)

    fun of(source: Source): Color = if (source == Source.sniffies) sniffies else grindr
}

/** Privacy mode: blur every photo until tapped. */
object PrivacyState {
    var on by mutableStateOf(false)
}

/** Tiny Sniffies and Grindr logos are on unless the user turns them off in Accounts. */
object NetworkLogosState {
    var on by mutableStateOf(true)
}

/** Light green glow around a name when that person is online. */
fun TextStyle.onlineGlow(online: Boolean): TextStyle =
    if (!online) this else copy(
        shadow = Shadow(
            color = CB.onlineGlow.copy(alpha = 0.95f),
            offset = Offset.Zero,
            blurRadius = 16f,
        ),
    )

@Composable
fun FagbookTheme(content: @Composable () -> Unit) {
    val increased = if (Build.VERSION.SDK_INT >= 34) systemIncreasedContrast() else false
    CompositionLocalProvider(LocalIncreasedContrast provides increased) {
        FagbookMaterialTheme(content)
    }
}

@androidx.annotation.RequiresApi(34)
@Composable
private fun systemIncreasedContrast(): Boolean {
    val context = LocalContext.current
    val manager = remember(context) { context.getSystemService(UiModeManager::class.java) }
        ?: return false
    var increased by remember(manager) { mutableStateOf(manager.contrast > 0f) }
    DisposableEffect(manager, context) {
        val listener = UiModeManager.ContrastChangeListener { increased = it > 0f }
        manager.addContrastChangeListener(context.mainExecutor, listener)
        increased = manager.contrast > 0f
        onDispose { manager.removeContrastChangeListener(listener) }
    }
    return increased
}

@Composable
private fun FagbookMaterialTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = CB.blue,
            onPrimary = CB.ink,
            background = CB.background,
            onBackground = CB.text,
            surface = CB.background,
            onSurface = CB.text,
            surfaceVariant = CB.card,
            onSurfaceVariant = CB.muted,
            outline = CB.line,
            error = CB.danger,
        ),
        content = content,
    )
}

/** The Sniffies or Grindr mark: a tiny site logo, or plain small text when logos are off. */
@Composable
fun SourceTag(source: Source) {
    if (NetworkLogosState.on) {
        Box(
            Modifier
                .size(19.dp)
                .clip(CircleShape)
                .background(Color.Black.copy(alpha = 0.45f)),
            contentAlignment = Alignment.Center,
        ) {
            Image(
                painter = painterResource(
                    if (source == Source.sniffies) R.drawable.ic_network_sniffies else R.drawable.ic_network_grindr,
                ),
                contentDescription = source.label,
                contentScale = ContentScale.Fit,
                modifier = Modifier.size(13.dp),
            )
        }
    } else {
        Text(
            source.label,
            style = TextStyle(
                color = CB.text,
                fontSize = 10.sp,
                fontWeight = FontWeight.SemiBold,
                shadow = Shadow(Color.Black.copy(alpha = 0.85f), Offset.Zero, 4f),
            ),
        )
    }
}

/** Small picture icon, like the iOS photo drawer button (no emoji). */
val PhotoGlyph: ImageVector by lazy {
    ImageVector.Builder(
        name = "Photo",
        defaultWidth = 24.dp,
        defaultHeight = 24.dp,
        viewportWidth = 24f,
        viewportHeight = 24f,
    ).apply {
        path(fill = SolidColor(Color.White)) {
            moveTo(21f, 19f)
            verticalLineTo(5f)
            curveTo(21f, 3.9f, 20.1f, 3f, 19f, 3f)
            horizontalLineTo(5f)
            curveTo(3.9f, 3f, 3f, 3.9f, 3f, 5f)
            verticalLineTo(19f)
            curveTo(3f, 20.1f, 3.9f, 21f, 5f, 21f)
            horizontalLineTo(19f)
            curveTo(20.1f, 21f, 21f, 20.1f, 21f, 19f)
            close()
            moveTo(8.5f, 13.5f)
            lineTo(11f, 16.51f)
            lineTo(14.5f, 12f)
            lineTo(19f, 18f)
            horizontalLineTo(5f)
            lineTo(8.5f, 13.5f)
            close()
        }
    }.build()
}

/** Eye icon for Privacy mode reveal (no emoji). */
val EyeGlyph: ImageVector by lazy {
    ImageVector.Builder(
        name = "Eye",
        defaultWidth = 24.dp,
        defaultHeight = 24.dp,
        viewportWidth = 24f,
        viewportHeight = 24f,
    ).apply {
        path(fill = SolidColor(Color.White), pathFillType = PathFillType.EvenOdd) {
            moveTo(12f, 5f)
            curveTo(7f, 5f, 3f, 8f, 1f, 12f)
            curveTo(3f, 16f, 7f, 19f, 12f, 19f)
            curveTo(17f, 19f, 21f, 16f, 23f, 12f)
            curveTo(21f, 8f, 17f, 5f, 12f, 5f)
            close()
            moveTo(12f, 7.6f)
            curveTo(14.43f, 7.6f, 16.4f, 9.57f, 16.4f, 12f)
            curveTo(16.4f, 14.43f, 14.43f, 16.4f, 12f, 16.4f)
            curveTo(9.57f, 16.4f, 7.6f, 14.43f, 7.6f, 12f)
            curveTo(7.6f, 9.57f, 9.57f, 7.6f, 12f, 7.6f)
            close()
            moveTo(12f, 9.6f)
            curveTo(13.33f, 9.6f, 14.4f, 10.67f, 14.4f, 12f)
            curveTo(14.4f, 13.33f, 13.33f, 14.4f, 12f, 14.4f)
            curveTo(10.67f, 14.4f, 9.6f, 13.33f, 9.6f, 12f)
            curveTo(9.6f, 10.67f, 10.67f, 9.6f, 12f, 9.6f)
            close()
        }
    }.build()
}

/**
 * An image with a placeholder. When Privacy mode is on, photos stay blurred
 * behind an eye button until tapped, then hide themselves again.
 */
@Composable
fun RemoteImage(
    urls: List<String>,
    modifier: Modifier = Modifier,
    fill: Boolean = true,
    privacy: Boolean = true,
    eyeSize: Int = 26,
    onTap: (() -> Unit)? = null,
) {
    var revealed by remember { mutableStateOf(false) }
    val locked = privacy && PrivacyState.on && !revealed
    LaunchedEffect(revealed, PrivacyState.on) {
        if (!PrivacyState.on) revealed = false
        if (revealed) {
            delay(2000)
            revealed = false
        }
    }
    Box(
        modifier.then(if (onTap != null) Modifier.clickable { onTap() } else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        val url = urls.firstOrNull()
        if (url != null) {
            AsyncImage(
                model = url,
                contentDescription = null,
                contentScale = if (fill) ContentScale.Crop else ContentScale.Fit,
                modifier = Modifier.fillMaxSize().then(if (locked) Modifier.blur(24.dp) else Modifier),
            )
        } else {
            Box(Modifier.fillMaxSize().background(CB.card), contentAlignment = Alignment.Center) {
                Icon(
                    Icons.Default.AccountCircle,
                    contentDescription = null,
                    tint = CB.line,
                    modifier = Modifier.size(36.dp),
                )
            }
        }
        if (locked) {
            Box(Modifier.matchParentSize().background(Color.Black.copy(alpha = 0.4f)))
            Box(
                Modifier
                    .size(eyeSize.dp)
                    .clip(CircleShape)
                    .background(CB.blue)
                    .clickable { revealed = true },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    EyeGlyph,
                    contentDescription = "Show photo",
                    tint = CB.ink,
                    modifier = Modifier.size((eyeSize * 0.62f).dp),
                )
            }
        }
    }
}
