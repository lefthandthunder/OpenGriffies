package website.ctrlaltorion.opengriffies

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

/** The purple color Grindr uses for the Hosting and Right Now emblems. */
val GrindrHostingPurple = Color(0xFFB18CFF)

/** True when Grindr says this profile has an active Right Now or Hosting emblem. */
fun rightNowLabel(status: String?): String? = when (status?.uppercase()) {
    "HOSTING" -> "🏠 Hosting"
    "NOT_HOSTING" -> "⚡ Right Now"
    else -> null
}

/** The Right Now and Albums controls in the Grindr part of the Accounts tab. */
@Composable
fun RightNowSection(model: AppModel, onOpenAlbums: () -> Unit) {
    var editing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(model.grindrEmail) {
        if (model.grindrEmail != null) model.refreshRightNow()
    }
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(CB.card).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("Right Now", color = CB.text, fontWeight = FontWeight.Bold, fontSize = 16.sp)
        val post = model.rightNowPost?.takeIf { it.active }
        if (post != null) {
            Text(
                if (post.hosting) "Your post is up with the 🏠 Hosting emblem." else "Your post is up as ⚡ Right Now.",
                color = GrindrHostingPurple,
                fontWeight = FontWeight.SemiBold,
                fontSize = 14.sp,
            )
            if (post.text.isNotEmpty()) Text(post.text, color = CB.text, fontSize = 13.sp)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Hosting emblem (purple house)", color = CB.text, modifier = Modifier.weight(1f), fontSize = 13.sp)
                Switch(
                    checked = post.hosting,
                    enabled = !model.rightNowBusy,
                    onCheckedChange = { on ->
                        scope.launch {
                            runCatching { model.setRightNowHosting(on) }
                                .onFailure { model.notice = it.message ?: "Could not change the post." }
                        }
                    },
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(
                    onClick = { editing = true },
                    enabled = !model.rightNowBusy,
                    colors = ButtonDefaults.buttonColors(containerColor = CB.blue, contentColor = CB.ink),
                ) { Text("Edit post", fontWeight = FontWeight.Bold) }
                OutlinedButton(
                    onClick = {
                        if (!model.rightNowBusy) scope.launch {
                            runCatching { model.endRightNow() }
                                .onFailure { model.notice = it.message ?: "Could not end the post." }
                        }
                    },
                    enabled = !model.rightNowBusy,
                ) { Text("End post", color = CB.danger) }
            }
        } else {
            Text(
                "Post to Grindr Right Now. Turn on Hosting to show the purple house emblem.",
                color = CB.muted,
                fontSize = 12.sp,
            )
            Button(
                onClick = { editing = true },
                enabled = !model.rightNowBusy,
                colors = ButtonDefaults.buttonColors(containerColor = CB.blue, contentColor = CB.ink),
                modifier = Modifier.fillMaxWidth(),
            ) { Text("Post Right Now", fontWeight = FontWeight.Bold) }
        }
        model.rightNowRemaining?.let { Text("Right Now posts left on this account: $it", color = CB.muted, fontSize = 12.sp) }
        OutlinedButton(onClick = onOpenAlbums, modifier = Modifier.fillMaxWidth()) { Text("Albums shared with you") }
    }
    if (editing) RightNowDialog(model) { editing = false }
}

@Composable
private fun RightNowDialog(model: AppModel, onClose: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val current = model.rightNowPost?.takeIf { it.active }
    var text by remember { mutableStateOf(current?.text ?: "") }
    var hosting by remember { mutableStateOf(current?.hosting ?: false) }
    var photo by remember { mutableStateOf<ByteArray?>(null) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val data = runCatching { ImagePrep.jpeg(context, uri) }.getOrNull()
            if (data == null) {
                error = "That photo couldn't be read."
            } else {
                photo = data
                error = null
            }
        }
    }
    AlertDialog(
        onDismissRequest = { if (!busy) onClose() },
        title = { Text(if (current != null) "Edit Right Now post" else "Post Right Now") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedTextField(
                    value = text,
                    onValueChange = { if (it.length <= 140) text = it },
                    label = { Text("What are you up to? (optional)") },
                    modifier = Modifier.fillMaxWidth(),
                )
                Text("${text.length}/140", color = CB.muted, fontSize = 11.sp)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("🏠 Hosting (purple house emblem)", color = CB.text, modifier = Modifier.weight(1f), fontSize = 13.sp)
                    Switch(checked = hosting, onCheckedChange = { hosting = it }, enabled = !busy)
                }
                Text(
                    "When off, the post shows the usual Right Now lightning emblem.",
                    color = CB.muted,
                    fontSize = 11.sp,
                )
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = { picker.launch("image/*") }, enabled = !busy) {
                        Text(if (photo == null) "Add photo" else "Change photo")
                    }
                    if (photo != null) TextButton(onClick = { photo = null }, enabled = !busy) { Text("Remove") }
                }
                if (current != null) {
                    Text("Saving replaces the photo on your post.", color = CB.muted, fontSize = 11.sp)
                }
                error?.let { Text(it, color = CB.danger, fontSize = 12.sp) }
            }
        },
        confirmButton = {
            TextButton(
                onClick = {
                    scope.launch {
                        busy = true
                        error = null
                        try {
                            model.saveRightNow(text, hosting, photo)
                            onClose()
                        } catch (e: Exception) {
                            error = e.message ?: "Could not post."
                        }
                        busy = false
                    }
                },
                enabled = !busy,
            ) { Text(if (busy) "Posting…" else if (current != null) "Save" else "Post") }
        },
        dismissButton = { TextButton(onClick = onClose, enabled = !busy) { Text("Cancel") } },
        containerColor = CB.card,
        textContentColor = CB.text,
        titleContentColor = CB.text,
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AlbumsScreen(model: AppModel, onBack: () -> Unit, onOpen: (SharedAlbum) -> Unit) {
    var error by remember { mutableStateOf<String?>(null) }
    var search by remember { mutableStateOf("") }
    val query = search.trim()
    val matching = model.sharedAlbums.filter {
        query.isEmpty() || it.name.contains(query, ignoreCase = true) || it.ownerName.contains(query, ignoreCase = true)
    }
    LaunchedEffect(Unit) {
        error = null
        runCatching { model.loadAlbums() }.onFailure { error = it.message ?: "Could not load albums." }
    }
    Column(Modifier.fillMaxSize().background(CB.background)) {
        TopAppBar(
            navigationIcon = {
                IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = CB.text) }
            },
            title = { Text("Albums shared with you", fontWeight = FontWeight.Bold) },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = CB.background, titleContentColor = CB.text),
        )
        error?.let { Text(it, color = CB.danger, fontSize = 13.sp, modifier = Modifier.padding(horizontal = 14.dp)) }
        if (model.loadingAlbums && model.sharedAlbums.isEmpty()) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = CB.blue) }
            return@Column
        }
        if (model.sharedAlbums.isEmpty()) {
            Box(Modifier.fillMaxSize().padding(20.dp), contentAlignment = Alignment.Center) {
                Text(
                    if (error == null) "No albums shared with you yet." else "Could not load albums.",
                    color = CB.muted,
                    textAlign = TextAlign.Center,
                )
            }
            return@Column
        }
        OutlinedTextField(
            value = search, onValueChange = { search = it },
            label = { Text("Album or sender") }, singleLine = true,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp),
        )
        if (matching.isEmpty()) Text("No matching albums.", color = CB.muted, modifier = Modifier.padding(14.dp))
        LazyVerticalGrid(
            columns = GridCells.Adaptive(minSize = 140.dp),
            modifier = Modifier.fillMaxSize(),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
            contentPadding = PaddingValues(14.dp),
        ) {
            items(matching, key = { it.albumId }) { album ->
                Column(
                    Modifier
                        .clip(RoundedCornerShape(12.dp))
                        .background(CB.card)
                        .clickable { onOpen(album) },
                ) {
                    Box(Modifier.fillMaxWidth().aspectRatio(1f).background(CB.background)) {
                        RemoteImage(
                            listOfNotNull(album.cover),
                            modifier = Modifier.fillMaxSize(),
                            fill = true,
                            seed = "album:${album.albumId}",
                        )
                        if (album.unseen) {
                            Box(
                                Modifier.align(Alignment.TopEnd).padding(6.dp).size(10.dp)
                                    .clip(RoundedCornerShape(50)).background(CB.blue),
                            )
                        }
                    }
                    Column(Modifier.padding(8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(
                            album.name.ifEmpty { "Album" },
                            color = CB.text,
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 13.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        val owner = album.ownerName.ifEmpty { "Shared album" }
                        Text(owner, color = CB.muted, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        val counts = listOfNotNull(
                            album.imageCount.takeIf { it > 0 }?.let { "$it photo" + if (it == 1) "" else "s" },
                            album.videoCount.takeIf { it > 0 }?.let { "$it video" + if (it == 1) "" else "s" },
                        )
                        if (counts.isNotEmpty()) Text(counts.joinToString(" · "), color = CB.muted, fontSize = 11.sp)
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AlbumScreen(
    model: AppModel,
    item: SharedAlbum,
    onBack: () -> Unit,
    onOpenPhoto: (List<String>) -> Unit,
) {
    var album by remember { mutableStateOf<AlbumDetail?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(item.albumId) {
        album = null
        error = null
        try {
            album = model.openAlbum(item)
        } catch (e: Exception) {
            error = e.message ?: "Could not open this album."
        }
    }
    Column(Modifier.fillMaxSize().background(CB.background)) {
        TopAppBar(
            navigationIcon = {
                IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = CB.text) }
            },
            title = {
                Column {
                    Text(
                        album?.name?.takeIf { it.isNotEmpty() } ?: item.name.ifEmpty { "Album" },
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (item.ownerName.isNotEmpty()) Text(item.ownerName, color = CB.muted, fontSize = 12.sp)
                }
            },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = CB.background, titleContentColor = CB.text),
        )
        val detail = album
        if (detail == null) {
            Box(Modifier.fillMaxSize().padding(20.dp), contentAlignment = Alignment.Center) {
                if (error != null) Text(error!!, color = CB.danger, textAlign = TextAlign.Center)
                else CircularProgressIndicator(color = CB.blue)
            }
            return@Column
        }
        if (detail.locked) {
            Text(
                "Locked or expired for this account. These are blurred previews only.",
                color = CB.muted,
                fontSize = 12.sp,
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 6.dp),
            )
        }
        LazyVerticalGrid(
            columns = GridCells.Adaptive(minSize = 110.dp),
            modifier = Modifier.fillMaxSize(),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
            contentPadding = PaddingValues(2.dp),
        ) {
            items(detail.content, key = { it.contentId }) { slide ->
                Box(
                    Modifier.aspectRatio(1f).clip(RoundedCornerShape(2.dp)).background(CB.card)
                        .clickable(enabled = !detail.locked && !slide.isVideo) { onOpenPhoto(listOf(slide.url)) },
                ) {
                    RemoteImage(
                        listOf(slide.thumbUrl),
                        modifier = Modifier.fillMaxSize(),
                        fill = true,
                        seed = "album:${detail.albumId}:${slide.contentId}",
                    )
                    if (slide.isVideo) {
                        Text(
                            "▶",
                            color = Color.White,
                            fontSize = 18.sp,
                            modifier = Modifier
                                .align(Alignment.Center)
                                .clip(RoundedCornerShape(50))
                                .background(Color.Black.copy(alpha = 0.55f))
                                .padding(horizontal = 10.dp, vertical = 4.dp),
                        )
                    }
                }
            }
        }
    }
}
