package website.chillboyzclub.fagbook

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import kotlinx.coroutines.launch
import java.util.Locale

@Composable
fun AccountsScreen(
    model: AppModel,
    onEditProfile: () -> Unit,
    onMap: () -> Unit,
    onViews: () -> Unit,
    onBlocked: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var testingBark by remember { mutableStateOf(false) }
    var testingAway by remember { mutableStateOf(false) }
    var providerMenu by remember { mutableStateOf(false) }
    var themeMenu by remember { mutableStateOf(false) }
    var anonymousSetup by remember { mutableStateOf(false) }
    var anonymousBusy by remember { mutableStateOf(false) }

    if (anonymousSetup) {
        AnonymousSetupDialog(
            onCookies = { jar ->
                anonymousSetup = false
                scope.launch {
                    anonymousBusy = true
                    try {
                        model.enableAnonymousWithCookies(jar)
                    } catch (e: Exception) {
                        model.notice = e.message ?: "Could not start Anonymous mode."
                    }
                    anonymousBusy = false
                }
            },
            onClose = { anonymousSetup = false },
        )
    }

    val requestLocation = {
        scope.launch {
            val point = LocationProvider.current(context)
            if (point == null) {
                model.notice = "Could not get your location. Check that location is on."
            } else {
                model.usePoint(point.lat, point.lng, LocationMode.live)
            }
        }
    }
    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
        if (result.values.any { it }) {
            requestLocation()
        } else {
            model.notice = "Location permission is needed for live location."
        }
    }

    Column(
        Modifier.fillMaxSize().background(CB.background).verticalScroll(rememberScrollState()).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text("Accounts", color = CB.text, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        SignInCard(model, Source.sniffies, onEditProfile = onEditProfile)
        SignInCard(model, Source.grindr)
        if (model.grindrEmail != null) {
            OutlinedButton(onClick = onViews, modifier = Modifier.fillMaxWidth()) { Text("Recent views (Grindr)") }
        }

        var neutralIcon by remember(context) { mutableStateOf(LauncherIcon.isNeutral(context)) }
        var iconChangeFailed by remember { mutableStateOf(false) }
        Card(stringResource(R.string.launcher_icon_title)) {
            Text(stringResource(R.string.launcher_icon_description), color = CB.muted, fontSize = 12.sp)
            OutlinedButton(
                onClick = {
                    iconChangeFailed = !LauncherIcon.setNeutral(context, !neutralIcon)
                    neutralIcon = LauncherIcon.isNeutral(context)
                },
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(stringResource(if (neutralIcon) R.string.launcher_icon_restore else R.string.launcher_icon_neutral))
            }
            if (iconChangeFailed) {
                Text(stringResource(R.string.launcher_icon_error), color = CB.text, fontSize = 12.sp)
            }
        }

        // Anonymous mode
        Card("Anonymous mode") {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Anonymous mode", color = CB.text, modifier = Modifier.weight(1f))
                Switch(
                    checked = model.anonymousMode,
                    onCheckedChange = { on ->
                        if (anonymousBusy) return@Switch
                        if (on) {
                            if (model.hasAnonymousBurner) {
                                scope.launch {
                                    anonymousBusy = true
                                    try {
                                        model.enableAnonymousMode()
                                    } catch (e: Exception) {
                                        model.notice = e.message ?: "Could not start Anonymous mode."
                                    }
                                    anonymousBusy = false
                                }
                            } else {
                                anonymousSetup = true
                            }
                        } else {
                            scope.launch {
                                anonymousBusy = true
                                model.disableAnonymousMode()
                                anonymousBusy = false
                            }
                        }
                    },
                    enabled = !anonymousBusy,
                )
            }
            Text(
                "This mode summons an anonymous burner account and takes your main account temporarily ‘logged out’ so that you can message someone anonymously. If you have someone specific and you don’t want to lose their profile, save them as a favorite and their profile will persist indefinitely.",
                color = CB.muted,
                fontSize = 12.sp,
            )
            Text(
                "The first time, a browser page opens. Tap Use Anonymously, confirm your birth year and that you are 18+, and finish the shape check. This is Sniffies’ own age and human check. Turning Anonymous mode off logs the burner out, and Sniffies deletes it.",
                color = CB.muted,
                fontSize = 12.sp,
            )
            if (model.anonymousMode) {
                Text("Anonymous burner is active. Your main Sniffies account is signed out for now.", color = CB.blue, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            }
        }

        // Blocked pairs
        Card("Blocked pairs") {
            Text(
                "Your Sniffies blocked pair list. Each blocked UID opens with profile info that is pulled with the anonymous burner.",
                color = CB.muted,
                fontSize = 12.sp,
            )
            OutlinedButton(onClick = onBlocked, modifier = Modifier.fillMaxWidth()) { Text("Open blocked pairs") }
        }

        // Stay active in the background
        Card("Background") {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Stay active in the background", color = CB.text, modifier = Modifier.weight(1f))
                Switch(
                    checked = model.backgroundActive,
                    onCheckedChange = { on ->
                        model.updateBackgroundActive(on)
                        KeepAliveService.sync(context, model)
                    },
                )
            }
            Text(
                "Keeps the app polling, sending Bark alerts and answering with Away AI while it is not on screen. Android shows a small ongoing notification for this. It uses more battery.",
                color = CB.muted,
                fontSize = 12.sp,
            )
        }

        // Widgets and chat markers
        Card("Widgets and chat markers") {
            Box {
                OutlinedButton(onClick = { themeMenu = true }, modifier = Modifier.fillMaxWidth()) {
                    Text("Widget theme: ${widgetThemeLabel(model.widgetTheme)}", color = CB.text)
                }
                DropdownMenu(expanded = themeMenu, onDismissRequest = { themeMenu = false }) {
                    for ((key, label) in listOf("steel" to "Steel", "tactical" to "Tactical", "leather" to "Leather", "crimson" to "Crimson")) {
                        DropdownMenuItem(
                            text = { Text(label) },
                            onClick = {
                                model.updateWidgetTheme(key)
                                themeMenu = false
                            },
                        )
                    }
                }
            }
            Text(
                when (model.widgetTheme) {
                    "tactical" -> "Matte black and olive drab with sand accents."
                    "leather" -> "Deep brown leather with warm tan."
                    "crimson" -> "Black and dark red with a silver edge."
                    else -> "Gunmetal grey with steel blue. Clean and sharp."
                },
                color = CB.muted,
                fontSize = 12.sp,
            )
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Show network logos", color = CB.text, modifier = Modifier.weight(1f))
                Switch(checked = model.networkLogos, onCheckedChange = { model.updateNetworkLogos(it) })
            }
            Text(
                "A tiny Sniffies or Grindr logo marks each profile. When off, the network shows as plain small text. Online profiles show a light green glow around their name.",
                color = CB.muted,
                fontSize = 12.sp,
            )
            Text(
                "Widgets use this theme and the network logo setting. Add fagbook widgets from your home screen: Inbox, Chats, FAG logo, and fagbook Recap.",
                color = CB.muted,
                fontSize = 12.sp,
            )
        }

        // Location
        Card("Location") {
            val point = model.livePoint
            val locationText = if (model.locationMode != LocationMode.home && point != null) {
                String.format(
                    Locale.US, "%s (%.3f, %.3f)",
                    if (model.locationMode == LocationMode.pin) "Map pin" else "Live location",
                    point.lat, point.lng,
                )
            } else if (model.sniffiesEmail == null) {
                "Not set. Turn on live location so Grindr knows where you are."
            } else {
                "Your Sniffies account location."
            }
            Text(locationText, color = CB.muted, fontSize = 13.sp)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(
                    onClick = {
                        val fine = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                        val coarse = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                        if (fine || coarse) requestLocation() else permissionLauncher.launch(
                            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION),
                        )
                    },
                    enabled = !model.updatingLocation,
                    colors = ButtonDefaults.buttonColors(containerColor = CB.blue, contentColor = CB.ink),
                ) { Text(if (model.updatingLocation) "Updating…" else "Use live location") }
                OutlinedButton(onClick = onMap, enabled = !model.updatingLocation) { Text("Choose on map") }
            }
            if (model.locationMode != LocationMode.home) {
                OutlinedButton(
                    onClick = { scope.launch { model.useHomeLocation() } },
                    enabled = !model.updatingLocation && model.sniffiesEmail != null,
                ) { Text("Use account location") }
            }
            Text("Live location and a map pin both move your Sniffies and Grindr profiles there.", color = CB.muted, fontSize = 12.sp)
        }

        // Privacy mode
        Card("Privacy mode") {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Blur photos", color = CB.text, modifier = Modifier.weight(1f))
                Switch(checked = model.privacyMode, onCheckedChange = { model.updatePrivacyMode(it) })
            }
            Text("Blurs every photo until you tap the eye. It hides again after 2 seconds.", color = CB.muted, fontSize = 12.sp)
        }

        // Bark alerts
        Card("Message alerts") {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Send new messages to Bark", color = CB.text, modifier = Modifier.weight(1f))
                Switch(checked = model.barkEnabled, onCheckedChange = { model.updateBarkEnabled(it) })
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Include message text in alerts", color = CB.text, modifier = Modifier.weight(1f))
                Switch(checked = model.barkShowPreview, onCheckedChange = { model.updateBarkShowPreview(it) })
            }
            Text(
                "When off, alerts keep the sender's name but the body only says \"New message\".",
                color = CB.muted,
                fontSize = 12.sp,
            )
            OutlinedTextField(
                value = model.barkKey,
                onValueChange = { model.updateBarkKey(it) },
                placeholder = { Text("Bark push key or URL") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            OutlinedTextField(
                value = model.barkServer,
                onValueChange = { model.updateBarkServer(it) },
                placeholder = { Text("Bark server (optional, default https://api.day.app)") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            OutlinedButton(
                onClick = {
                    testingBark = true
                    scope.launch {
                        model.testBark()
                        testingBark = false
                    }
                },
                enabled = !testingBark && model.barkKey.trim().isNotEmpty(),
            ) { Text(if (testingBark) "Sending…" else "Send test") }
            Text(
                "In the Bark app home screen, copy the push key or example URL. Do not use the Device Token from Bark settings. Leave the server empty for api.day.app. Alerts arrive when a new message comes in while fagbook is open or kept active in the background.",
                color = CB.muted,
                fontSize = 12.sp,
            )
        }

        // Away messages
        Card("Away messages") {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Let AI answer new chats", color = CB.text, modifier = Modifier.weight(1f))
                Switch(checked = model.awayEnabled, onCheckedChange = { model.updateAwayEnabled(it) })
            }
            Text("When on, the AI answers new incoming chats for you. It starts from the moment you turn it on.", color = CB.muted, fontSize = 12.sp)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Individual AI toggle", color = CB.text, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                Switch(checked = model.individualAIEnabled, onCheckedChange = { model.updateIndividualAIEnabled(it) })
            }
            Text("When on, each chat shows an AI switch in its top right corner. That switch answers only that chat, even when Away messages is off. It uses the same provider, key and prompt.", color = CB.muted, fontSize = 12.sp)
            Box {
                OutlinedButton(onClick = { providerMenu = true }, modifier = Modifier.fillMaxWidth()) {
                    Text("Provider: ${model.awayProvider.label}", color = CB.text)
                }
                DropdownMenu(expanded = providerMenu, onDismissRequest = { providerMenu = false }) {
                    for (p in AwayProvider.entries) {
                        DropdownMenuItem(
                            text = { Text(p.label) },
                            onClick = {
                                model.updateAwayProvider(p)
                                providerMenu = false
                            },
                        )
                    }
                }
            }
            OutlinedTextField(
                value = model.awayKey,
                onValueChange = { model.updateAwayKey(it) },
                placeholder = { Text("AI API key") },
                singleLine = true,
                visualTransformation = PasswordVisualTransformation(),
                modifier = Modifier.fillMaxWidth(),
            )
            OutlinedTextField(
                value = model.awayPrompt,
                onValueChange = { model.updateAwayPrompt(it) },
                placeholder = { Text("Custom prompt (optional)") },
                modifier = Modifier.fillMaxWidth(),
                maxLines = 6,
            )
            OutlinedTextField(
                value = model.awayModel,
                onValueChange = { model.updateAwayModel(it) },
                placeholder = { Text("Model (optional, uses provider default)") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            if (model.awayProvider == AwayProvider.custom) {
                OutlinedTextField(
                    value = model.awayBase,
                    onValueChange = { model.updateAwayBase(it) },
                    placeholder = { Text("API base URL, e.g. https://api.example.com/v1") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            OutlinedButton(
                onClick = {
                    testingAway = true
                    scope.launch {
                        model.testAway()
                        testingAway = false
                    }
                },
                enabled = !testingAway && model.awayKey.trim().isNotEmpty(),
            ) { Text(if (testingAway) "Testing…" else "Test AI reply") }
            Text(
                "Mistral is the default. Auto picks the provider from the key shape. Leave the prompt empty and the AI only sees the chat messages. The key is kept in this app's private storage on this phone.",
                color = CB.muted,
                fontSize = 12.sp,
            )
        }

        Text(
            "fagbook 0.4.0 · Sign-ins and keys are kept only on this phone and sent only to Sniffies, Grindr, and the AI or Bark service you set up.",
            color = CB.muted,
            fontSize = 12.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

@Composable
private fun Card(title: String, content: @Composable () -> Unit) {
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(CB.card).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(title, color = CB.text, fontWeight = FontWeight.Bold)
        content()
    }
}

private fun widgetThemeLabel(key: String): String = when (key) {
    "tactical" -> "Tactical"
    "leather" -> "Leather"
    "crimson" -> "Crimson"
    else -> "Steel"
}
