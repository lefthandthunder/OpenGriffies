package website.ctrlaltorion.opengriffies

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Collections

/** Set by MainActivity so the app knows when it is on screen. */
object AppState {
    // Activity and foreground service run in the same process, on Main.
    private var sharedModel: AppModel? = null
    fun model(context: Context): AppModel = sharedModel ?: AppModel(context.applicationContext).also { sharedModel = it }

    @Volatile var foreground: Boolean = false
}

object WidgetSync {
    private const val PREFS = "opengriffies_widgets"
    private const val KEY_SNAPSHOT = "snapshot"
    private const val MESSAGE_CHANNEL = "opengriffies_messages"

    private val io = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val inFlight: MutableSet<String> = Collections.synchronizedSet(HashSet())

    fun avatarDir(context: Context): File =
        File(context.filesDir, "widget_avatars").apply { mkdirs() }

    private fun avatarName(source: String, userId: String, url: String): String {
        val raw = "$source|$userId|$url"
        val clean = "$source-${userId.take(12)}-${Integer.toHexString(raw.hashCode())}"
        return clean.replace(Regex("[^A-Za-z0-9._-]"), "_") + ".img"
    }

    fun loadSnapshot(context: Context): JSONObject {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_SNAPSHOT, null)
        if (raw.isNullOrBlank()) return JSONObject()
        return try {
            JSONObject(raw)
        } catch (e: Exception) {
            JSONObject()
        }
    }

    private fun saveSnapshot(context: Context, snap: JSONObject) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY_SNAPSHOT, snap.toString()).apply()
    }

    /** Write a fresh snapshot for the widgets and start missing avatar downloads. */
    fun sync(context: Context, model: AppModel) {
        try {
            val snap = JSONObject()
            val now = System.currentTimeMillis()
            snap.put("updatedAt", now)
            snap.put("signedIn", model.signedInAnywhere)
            snap.put("theme", model.widgetTheme)
            snap.put("showLogos", model.networkLogos)
            snap.put("privacy", model.privacyMode)
            snap.put("unreadTotal", model.unreadTotal)
            snap.put("onlineNow", model.conversations.count { it.online })

            val list = JSONArray()
            for (convo in model.conversations.take(10)) {
                val photo = convo.photo.firstOrNull() ?: ""
                val file = if (photo.isNotBlank()) avatarName(convo.source.name, convo.userId, photo) else ""
                if (photo.isNotBlank() && file.isNotEmpty()) queueAvatar(context, file, photo)
                val item = JSONObject()
                item.put("id", convo.conversationId)
                item.put("userId", convo.userId)
                item.put("source", convo.source.name)
                item.put("name", convo.name)
                if (convo.age != null) item.put("age", convo.age)
                item.put("photo", photo)
                item.put("avatar", file)
                item.put("preview", convo.preview.take(140))
                item.put("lastAt", convo.lastAt ?: 0L)
                item.put("unread", convo.unread)
                item.put("mine", convo.mine)
                item.put("online", convo.online)
                list.put(item)
            }
            snap.put("conversations", list)

            val stats = JSONObject()
            stats.put("messagers", model.conversations.map { "${it.source.name}:${it.userId}" }.distinct().size)
            stats.put("totalChats", model.conversations.size)
            stats.put("unread", model.unreadTotal)
            stats.put("unreadChats", model.conversations.count { it.unread > 0 })
            stats.put("online", model.conversations.count { it.online })
            stats.put("grid", model.cards.size)
            stats.put("views", model.grindrViews?.total ?: 0)
            stats.put("sniffiesSignedIn", model.sniffiesEmail != null)
            stats.put("grindrSignedIn", model.grindrEmail != null)
            stats.put("away", model.awayEnabled && model.hasAIKey)
            snap.put("stats", stats)

            saveSnapshot(context, snap)
            WidgetRender.updateAll(context)
        } catch (e: Exception) {
            // Widgets are best effort. A bad snapshot must not stop chats or alerts.
        }
    }

    /** Called after each inbox refresh: watch for new messages, then update widgets. */
    fun handle(context: Context, model: AppModel, conversations: List<Conversation>) {
        try {
            val old = loadSnapshot(context)
            val oldList = old.optJSONArray("conversations") ?: JSONArray()
            val oldById = HashMap<String, JSONObject>()
            for (i in 0 until oldList.length()) {
                oldList.optJSONObject(i)?.let { oldById[it.optString("id", "")] = it }
            }
            val firstRun = !old.optBoolean("signedIn", false) || oldById.isEmpty()
            if (!firstRun && !AppState.foreground) {
                for (convo in conversations) {
                    if (convo.mine || convo.unread <= 0) continue
                    val prev = oldById[convo.conversationId]
                    val prevLast = prev?.optLong("lastAt", 0L) ?: 0L
                    val last = convo.lastAt ?: 0L
                    if (last > 0L && last != prevLast) notifyMessage(context, model, convo)
                }
            }
        } catch (e: Exception) {
            // Notification errors must never stop the inbox refresh.
        }
        sync(context, model)
    }

    private fun notifyMessage(context: Context, model: AppModel, convo: Conversation) {
        if (Build.VERSION.SDK_INT >= 33 && context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            return
        }
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(MESSAGE_CHANNEL) == null) {
            manager.createNotificationChannel(
                NotificationChannel(MESSAGE_CHANNEL, "New messages", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "New Sniffies and Grindr messages while OpenGriffies is in the background."
                },
            )
        }
        val title = if (model.privacyMode) {
            "OpenGriffies"
        } else {
            listOfNotNull(convo.name.takeIf { it.isNotBlank() }, convo.age?.toString())
                .joinToString(", ").ifBlank { convo.source.label }
        }
        val body = when {
            model.privacyMode -> "New message"
            !model.barkShowPreview -> "New message"
            convo.preview.isNotBlank() -> convo.preview
            else -> "New message"
        }
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("widget_open", "chat")
            putExtra("source", convo.source.name)
            putExtra("conversationId", convo.conversationId)
            putExtra("userId", convo.userId)
            putExtra("name", convo.name)
            putExtra("photo", convo.photo.firstOrNull() ?: "")
        }
        val pending = PendingIntent.getActivity(
            context,
            convo.conversationId.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = Notification.Builder(context, MESSAGE_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_opengriffies)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(pending)
            .build()
        try {
            manager.notify(convo.conversationId.hashCode(), notification)
        } catch (e: Exception) {
            // Ignore a blocked notification.
        }
    }

    private fun queueAvatar(context: Context, fileName: String, url: String) {
        if (!url.startsWith("http://") && !url.startsWith("https://")) return
        val file = File(avatarDir(context), fileName)
        if (file.exists() && file.length() > 0L) return
        if (!inFlight.add(fileName)) return
        io.launch {
            try {
                val (status, bytes) = HTTP.getBytes(
                    url,
                    listOf("User-Agent" to "Mozilla/5.0 (Linux; Android 14) opengriffies/0.4.0", "Accept" to "image/*"),
                    "photos",
                )
                if (status in 200..299 && bytes.isNotEmpty()) {
                    val tmp = File(file.parentFile, "$fileName.tmp")
                    tmp.writeBytes(bytes)
                    if (!tmp.renameTo(file)) {
                        file.writeBytes(bytes)
                        tmp.delete()
                    }
                }
            } catch (e: Exception) {
                // Keep the initial placeholder.
            } finally {
                inFlight.remove(fileName)
                Handler(Looper.getMainLooper()).post { WidgetRender.updateAll(context) }
            }
        }
    }
}

class InboxWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        WidgetRender.updateAll(context)
    }
}

class ChatsWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        WidgetRender.updateAll(context)
    }
}

class LogoWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        WidgetRender.updateAll(context)
    }
}

class RecapWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        WidgetRender.updateAll(context)
    }
}
