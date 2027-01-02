package io.github.kuozi1030.yurishelf.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import coil.request.ImageRequest
import io.github.kuozi1030.yurishelf.ui.theme.LocalYuriColors
import java.io.File

@Composable
fun BookCoverImage(
    title: String,
    coverPath: String?,
    coverURL: String?,
    coversDir: File,
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 8.dp
) {
    val colors = LocalYuriColors.current
    val context = LocalContext.current
    val shape = RoundedCornerShape(cornerRadius)

    val model: Any? = remember(coverPath, coverURL, coversDir) {
        val local = coverPath?.takeIf { it.isNotBlank() }?.let { File(coversDir, File(it).name) }
        when {
            local != null && local.exists() && local.length() > 0 -> local
            !coverURL.isNullOrBlank() -> {
                val builder = ImageRequest.Builder(context)
                    .data(coverURL)
                    .crossfade(true)
                if (coverURL.contains("kingstone.com.tw")) {
                    builder.addHeader("Referer", "https://www.kingstone.com.tw/")
                }
                builder.build()
            }
            else -> null
        }
    }

    Box(
        modifier = modifier
            .clip(shape)
            .background(colors.elevated)
            .border(0.5.dp, colors.border, shape),
        contentAlignment = Alignment.Center
    ) {
        if (model != null) {
            AsyncImage(
                model = model,
                contentDescription = title,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
        } else {
            Text(
                text = title.take(12),
                color = colors.textSecondary,
                fontSize = 10.sp,
                textAlign = TextAlign.Center,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(6.dp)
            )
        }
    }
}
