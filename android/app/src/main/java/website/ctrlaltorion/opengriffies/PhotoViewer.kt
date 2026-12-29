package website.ctrlaltorion.opengriffies

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.rememberTransformableState
import androidx.compose.foundation.gestures.transformable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.onSizeChanged
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil.compose.AsyncImage
import kotlinx.coroutines.launch

/** Full-screen photo viewer with pinch zoom, double-tap zoom and Close. */
@Composable
fun PhotoViewerDialog(urls: List<String>, onClose: () -> Unit) {
    var scale by remember { mutableStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    val state = rememberTransformableState { zoom, pan, _ ->
        val next = (scale * zoom).coerceIn(1f, 6f)
        scale = next
        offset = if (next <= 1f) Offset.Zero else Offset(offset.x + pan.x, offset.y + pan.y)
    }
    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Box(Modifier.fillMaxSize().background(Color.Black)) {
            AsyncImage(
                model = urls.firstOrNull(),
                contentDescription = null,
                contentScale = ContentScale.Fit,
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        scaleX = scale
                        scaleY = scale
                        translationX = offset.x
                        translationY = offset.y
                    }
                    .transformable(state)
                    .clickable(onClick = onClose),
            )
            IconButton(
                onClick = onClose,
                modifier = Modifier.align(Alignment.TopEnd).padding(12.dp),
            ) {
                Icon(Icons.Default.Close, contentDescription = "Close photo", tint = Color.White)
            }
        }
    }
}

/** The Photo drawer: saved chat photos from Sniffies and Grindr, plus a New photo button. */
@Composable
fun PhotoDrawerDialog(
    model: AppModel,
    hint: String,
    takenOnGrindrAvailable: Boolean = false,
    onSaved: suspend (DrawerPhoto) -> Unit,
    onNew: suspend (ByteArray, Boolean) -> Unit,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var photos by remember { mutableStateOf<List<DrawerPhoto>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var busy by remember { mutableStateOf(false) }
    var picked by remember { mutableStateOf<Uri?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) {
            error = null
            picked = uri
        }
    }
    LaunchedEffect(Unit) {
        photos = model.drawerPhotos()
        if (photos.isEmpty() && !model.signedInAnywhere) error = "Sign in to Sniffies or Grindr first."
        loading = false
    }
    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Column(Modifier.fillMaxSize().background(CB.background).padding(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Photos", color = CB.text, fontSize = 20.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                OutlinedButton(onClick = onClose) { Text("Close") }
            }
            if (hint.isNotEmpty()) {
                Text(hint, color = CB.muted, fontSize = 12.sp, modifier = Modifier.padding(vertical = 6.dp))
            }
            error?.let { Text(it, color = CB.danger, fontSize = 13.sp, modifier = Modifier.padding(vertical = 4.dp)) }
            if (loading) {
                Box(Modifier.fillMaxWidth().padding(top = 40.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = CB.blue)
                }
            } else if (photos.isEmpty()) {
                Text("No saved photos yet. Tap New photo to send one.", color = CB.muted, modifier = Modifier.padding(vertical = 20.dp))
            } else {
                LazyVerticalGrid(
                    columns = GridCells.Adaptive(minSize = 88.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                    contentPadding = PaddingValues(vertical = 8.dp),
                    modifier = Modifier.weight(1f),
                ) {
                    itemsIndexed(photos, key = { _, photo -> photo.id }) { index, photo ->
                        val label = stringResource(R.string.saved_photo_accessibility, index + 1, photo.source.label)
                        val sendLabel = stringResource(R.string.send_saved_photo_accessibility)
                        Box(
                            Modifier
                                .aspectRatio(1f)
                                .background(CB.card, RoundedCornerShape(10.dp))
                                .semantics { contentDescription = label }
                                .clickable(enabled = !busy, role = Role.Button, onClickLabel = sendLabel) {
                                    scope.launch {
                                        busy = true
                                        error = null
                                        try {
                                            onSaved(photo)
                                            onClose()
                                        } catch (e: Exception) {
                                            error = e.message ?: "Could not send that photo."
                                        }
                                        busy = false
                                    }
                                },
                        ) {
                            AsyncImage(
                                model = photo.urls.firstOrNull(),
                                contentDescription = null,
                                contentScale = ContentScale.Crop,
                                modifier = Modifier.fillMaxSize(),
                            )
                            Box(Modifier.align(Alignment.TopStart).padding(4.dp)) { SourceTag(photo.source) }
                        }
                    }
                }
            }
            Button(
                onClick = { picker.launch("image/*") },
                enabled = !busy,
                colors = ButtonDefaults.buttonColors(containerColor = CB.blue, contentColor = CB.ink),
                modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
            ) {
                Text("New photo", fontWeight = FontWeight.Bold)
            }
        }
    }
    picked?.let { uri ->
        PhotoCropDialog(
            context = context,
            uri = uri,
            takenOnGrindrAvailable = takenOnGrindrAvailable,
            onSend = { bytes, stamp ->
                busy = true
                error = null
                try {
                    onNew(bytes, stamp)
                    picked = null
                    onClose()
                } catch (e: Exception) {
                    error = e.message ?: "Could not send that photo."
                    throw e
                } finally {
                    busy = false
                }
            },
            onCancel = { if (!busy) picked = null },
        )
    }
}

/** Crop a new photo before sending it. The Taken on Grindr switch sits here too. */
@Composable
private fun PhotoCropDialog(
    context: Context,
    uri: Uri,
    takenOnGrindrAvailable: Boolean,
    onSend: suspend (ByteArray, Boolean) -> Unit,
    onCancel: () -> Unit,
) {
    var raw by remember { mutableStateOf<ByteArray?>(null) }
    var bitmap by remember { mutableStateOf<Bitmap?>(null) }
    var sidePx by remember { mutableStateOf(0f) }
    var zoom by remember { mutableStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    var stamp by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(uri) {
        try {
            val loaded = withContext(Dispatchers.IO) {
                val bytes = ImagePrep.read(context, uri)
                bytes to ImagePrep.upright(bytes)
            }
            raw = loaded.first
            bitmap = loaded.second
        } catch (e: Exception) {
            error = e.message ?: "That photo couldn't be read."
        }
    }
    val transform = rememberTransformableState { zoomChange, panChange, _ ->
        val next = (zoom * zoomChange).coerceIn(1f, 4f)
        zoom = next
        val img = bitmap
        if (img == null || sidePx <= 0f) {
            offset = offset + panChange
        } else {
            val move = offset + panChange
            val k = (sidePx / minOf(img.width, img.height).toFloat()) * next
            val maxX = maxOf(0f, (img.width * k - sidePx) / 2f)
            val maxY = maxOf(0f, (img.height * k - sidePx) / 2f)
            offset = Offset(move.x.coerceIn(-maxX, maxX), move.y.coerceIn(-maxY, maxY))
        }
    }
    Dialog(onDismissRequest = onCancel, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Column(Modifier.fillMaxSize().background(CB.background).padding(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Crop photo", color = CB.text, fontSize = 20.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                OutlinedButton(onClick = onCancel, enabled = !busy) { Text("Cancel") }
            }
            Text("Pinch to zoom. Drag to move the photo.", color = CB.muted, fontSize = 12.sp, modifier = Modifier.padding(vertical = 6.dp))
            error?.let { Text(it, color = CB.danger, fontSize = 13.sp, modifier = Modifier.padding(vertical = 4.dp)) }
            Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                val img = bitmap
                if (img == null) {
                    if (error == null) CircularProgressIndicator(color = CB.blue)
                } else {
                    Box(
                        Modifier
                            .aspectRatio(1f)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Color.Black)
                            .onSizeChanged { sidePx = minOf(it.width, it.height).toFloat() }
                            .transformable(transform),
                    ) {
                        Image(
                            bitmap = img.asImageBitmap(),
                            contentDescription = "Photo to crop",
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxSize().graphicsLayer {
                                scaleX = zoom
                                scaleY = zoom
                                translationX = offset.x
                                translationY = offset.y
                            },
                        )
                    }
                }
            }
            if (takenOnGrindrAvailable) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
                ) {
                    Column(Modifier.weight(1f)) {
                        Text("Taken on Grindr", color = CB.text, fontWeight = FontWeight.Bold)
                        Text("Adds the timestamp stamp. The photo looks just taken.", color = CB.muted, fontSize = 12.sp)
                    }
                    Switch(checked = stamp, onCheckedChange = { stamp = it }, enabled = !busy)
                }
            }
            Button(
                onClick = {
                    val bytes = raw ?: return@Button
                    val side = sidePx
                    if (side <= 0f) return@Button
                    val z = zoom
                    val off = offset
                    scope.launch {
                        busy = true
                        error = null
                        try {
                            val cropped = withContext(Dispatchers.IO) {
                                ImagePrep.cropSquare(bytes, z, off.x, off.y, side)
                            }
                            onSend(cropped, stamp)
                        } catch (e: Exception) {
                            error = e.message ?: "Could not send that photo."
                        }
                        busy = false
                    }
                },
                enabled = !busy && bitmap != null,
                colors = ButtonDefaults.buttonColors(containerColor = CB.blue, contentColor = CB.ink),
                modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
            ) {
                Text(if (busy) "Sending…" else "Send", fontWeight = FontWeight.Bold)
            }
        }
    }
}
