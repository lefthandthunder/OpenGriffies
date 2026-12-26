package website.chillboyzclub.fagbook

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

/**
 * Sniffies blocked pairs. The block list comes from the main account; profile info
 * for every blocked UID comes from the anonymous burner (blocked profiles are hidden
 * from the main account).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BlockedPairsScreen(model: AppModel, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    var setup by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { model.loadBlockedPairs() }

    if (setup) {
        AnonymousSetupDialog(
            onCookies = { jar ->
                setup = false
                scope.launch {
                    try {
                        model.saveAnonymousBurner(jar)
                    } catch (e: Exception) {
                        model.notice = e.message ?: "Could not create the anonymous burner."
                    }
                    model.loadBlockedPairs()
                }
            },
            onClose = { setup = false },
        )
    }

    Column(Modifier.fillMaxSize().background(CB.background)) {
        TopAppBar(
            navigationIcon = {
                IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = CB.text) }
            },
            title = { Text("Blocked pairs", fontWeight = FontWeight.Bold) },
            actions = {
                IconButton(onClick = { scope.launch { model.loadBlockedPairs() } }) {
                    Icon(Icons.Default.Refresh, contentDescription = "Refresh", tint = CB.blue)
                }
            },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = CB.background, titleContentColor = CB.text),
        )

        val items = model.blockedPairs
        if (model.blockedPairsLoading && items.isEmpty()) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = CB.blue)
            }
            return@Column
        }

        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            model.blockedPairsWarning?.let { warning ->
                item {
                    Text(
                        warning,
                        color = CB.muted,
                        fontSize = 13.sp,
                        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(CB.card).padding(14.dp),
                    )
                }
            }
            if (!model.hasAnonymousBurner && items.isNotEmpty()) {
                item {
                    Column(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(CB.card).padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Text("Anonymous burner needed", color = CB.text, fontWeight = FontWeight.Bold)
                        Text(
                            "Sniffies hides blocked profiles from the account that blocked them. Create an anonymous burner to pull profile info for every blocked UID. A browser page opens for Sniffies' age check and shape check.",
                            color = CB.muted,
                            fontSize = 12.sp,
                        )
                        Button(
                            onClick = { setup = true },
                            colors = ButtonDefaults.buttonColors(containerColor = CB.blue, contentColor = CB.ink),
                        ) { Text("Create anonymous burner") }
                    }
                }
            }
            if (items.isEmpty()) {
                item {
                    Text(
                        if (model.blockedPairsWarning == null) "No blocked pairs." else "",
                        color = CB.muted,
                        fontSize = 14.sp,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(top = 20.dp),
                    )
                }
            } else {
                item {
                    Text(
                        "${items.size} blocked ${if (items.size == 1) "pair" else "pairs"}",
                        color = CB.text,
                        fontWeight = FontWeight.Bold,
                        fontSize = 14.sp,
                        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(CB.card).padding(14.dp),
                    )
                }
                items(items, key = { it.userId }) { pair -> BlockedPairRow(pair) }
            }
        }
    }
}

@Composable
private fun BlockedPairRow(pair: BlockedPairProfile) {
    val profile = pair.profile
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(CB.card).padding(12.dp),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (profile != null && profile.photos.isNotEmpty()) {
            RemoteImage(
                profile.photos.flatten().take(2),
                modifier = Modifier.size(64.dp).clip(CircleShape),
                eyeSize = 20,
            )
        } else {
            Avatar(emptyList(), Source.sniffies, false, size = 64)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            if (profile != null) {
                val title = listOfNotNull(
                    profile.age?.let { "Age $it" },
                    profile.neighborhood.takeIf { it.isNotBlank() },
                ).joinToString(" · ").ifEmpty { "Sniffies profile" }
                Text(
                    title,
                    color = CB.text,
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 15.sp,
                )
                if (profile.blurb.isNotBlank()) {
                    Text(profile.blurb, color = CB.muted, fontSize = 12.sp, maxLines = 4)
                }
                val details = profile.stats
                    .filter { it.label !in listOf("Age", "Distance", "Last online", "Last seen", "Joined", "Updated") }
                    .take(5)
                    .joinToString(" · ") { "${it.label}: ${it.value}" }
                if (details.isNotBlank()) Text(details, color = CB.muted, fontSize = 12.sp)
                if (profile.online) Text("Online", color = CB.blue, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            } else {
                Text("Profile not loaded", color = CB.text, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
                pair.error?.let { Text(it, color = CB.muted, fontSize = 12.sp) }
            }
            Text("UID: ${pair.userId}", color = CB.muted, fontSize = 11.sp)
        }
    }
}
