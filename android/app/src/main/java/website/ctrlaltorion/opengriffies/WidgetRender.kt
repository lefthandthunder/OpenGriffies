package website.ctrlaltorion.opengriffies

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.text.format.DateUtils
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** One of the four widget colour themes. */
data class WidgetPalette(
    val bgRes: Int,
    val rowRes: Int,
    val badgeRes: Int,
    val accent: Int,
    val text: Int,
    val muted: Int,
)

fun paletteFor(key: String): WidgetPalette = when (key) {
    "tactical" -> WidgetPalette(
        R.drawable.widget_bg_tactical, R.drawable.widget_row_tactical, R.drawable.widget_badge_tactical,
        Color.rgb(0xC9, 0xB4, 0x7A), Color.rgb(0xF0, 0xEE, 0xE4), Color.rgb(0xA8, 0xA4, 0x8E),
    )
    "leather" -> WidgetPalette(
        R.drawable.widget_bg_leather, R.drawable.widget_row_leather, R.drawable.widget_badge_leather,
        Color.rgb(0xD9, 0xA0, 0x66), Color.rgb(0xF7, 0xEB, 0xDD), Color.rgb(0xC0, 0xA0, 0x84),
    )
    "crimson" -> WidgetPalette(
        R.drawable.widget_bg_crimson, R.drawable.widget_row_crimson, R.drawable.widget_badge_crimson,
        Color.rgb(0xE0, 0x52, 0x52), Color.rgb(0xF8, 0xEC, 0xEC), Color.rgb(0xB5, 0x8C, 0x8C),
    )
    else -> WidgetPalette(
        R.drawable.widget_bg_steel, R.drawable.widget_row_steel, R.drawable.widget_badge_steel,
        Color.rgb(0x7D, 0xC4, 0xF2), Color.rgb(0xF2, 0xF6, 0xFA), Color.rgb(0x9F, 0xB0, 0xC0),
    )
}

/** Builds RemoteViews for each home screen widget from the saved snapshot. */
object WidgetRender {
    private const val MAX_ROWS_INBOX = 4
    private const val MAX_ROWS_CHATS = 5

    fun updateAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        for (cls in listOf(
            InboxWidgetProvider::class.java,
            ChatsWidgetProvider::class.java,
            LogoWidgetProvider::class.java,
            RecapWidgetProvider::class.java,
        )) {
            val ids = manager.getAppWidgetIds(ComponentName(context, cls))
            for (id in ids) {
                val views = when (cls) {
                    InboxWidgetProvider::class.java -> renderList(context, WidgetSync.loadSnapshot(context), "inbox")
                    ChatsWidgetProvider::class.java -> renderList(context, WidgetSync.loadSnapshot(context), "chats")
                    LogoWidgetProvider::class.java -> renderLogo(context, WidgetSync.loadSnapshot(context))
                    else -> renderRecap(context, WidgetSync.loadSnapshot(context))
                }
                try {
                    manager.updateAppWidget(id, views)
                } catch (e: Exception) {
                    // A launcher can reject an update while the widget is being removed. Try again next sync.
                }
            }
        }
    }

    private fun openIntent(context: Context, configure: Intent.() -> Unit): Intent =
        Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            configure(this)
        }

    private fun pending(context: Context, requestCode: Int, intent: Intent): PendingIntent =
        PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun openTab(context: Context, tab: Int, refresh: Boolean = false): PendingIntent {
        val code = 9000 + tab + if (refresh) 100 else 0
        return pending(context, code, openIntent(context) {
            putExtra("widget_open", "tab")
            putExtra("widget_tab", tab)
            if (refresh) putExtra("widget_refresh", true)
        })
    }

    private fun renderList(context: Context, snap: JSONObject, kind: String): RemoteViews {
        val inbox = kind == "inbox"
        val layout = if (inbox) R.layout.widget_inbox else R.layout.widget_chats
        val views = RemoteViews(context.packageName, layout)
        val palette = paletteFor(snap.optString("theme", "steel"))
        val showLogos = snap.optBoolean("showLogos", true)
        val signedIn = snap.optBoolean("signedIn", false)
        val conversations = snap.optJSONArray("conversations") ?: JSONArray()
        val unread = snap.optInt("unreadTotal", 0)
        val online = snap.optInt("onlineNow", 0)

        views.setInt(R.id.widget_root, "setBackgroundResource", palette.bgRes)
        views.setTextViewText(R.id.widget_title, if (inbox) "Inbox" else "Chats")
        views.setTextColor(R.id.widget_title, palette.text)
        // the fixed "OpenGriffies" label is the first child of the header row.
        views.setTextColor(R.id.widget_subtitle, palette.muted)
        views.setTextColor(R.id.widget_empty, palette.muted)
        views.setTextColor(R.id.widget_footer, palette.muted)
        views.setTextColor(R.id.widget_refresh, palette.accent)

        val subtitle = when {
            !signedIn -> "Sign in to OpenGriffies to see your chats"
            unread > 0 -> "$unread unread · $online online"
            else -> "No unread · $online online"
        }
        views.setTextViewText(R.id.widget_subtitle, subtitle)

        views.removeAllViews(R.id.widget_list)
        if (!signedIn || conversations.length() == 0) {
            views.setViewVisibility(R.id.widget_list, View.GONE)
            views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
            views.setTextViewText(
                R.id.widget_empty,
                if (!signedIn) "Open OpenGriffies and sign in" else "No chats yet",
            )
        } else {
            views.setViewVisibility(R.id.widget_list, View.VISIBLE)
            views.setViewVisibility(R.id.widget_empty, View.GONE)
            val max = if (inbox) MAX_ROWS_INBOX else MAX_ROWS_CHATS
            var added = 0
            for (i in 0 until conversations.length()) {
                if (added >= max) break
                val convo = conversations.optJSONObject(i) ?: continue
                if (inbox && convo.optInt("unread", 0) <= 0 && added >= 2) continue
                views.addView(R.id.widget_list, renderRow(context, convo, palette, showLogos, kind, i))
                added++
            }
        }

        val stamp = timeText(snap.optLong("updatedAt", 0L))
        views.setTextViewText(
            R.id.widget_footer,
            if (signedIn) "Updated $stamp · tap to open" else "Tap to open OpenGriffies",
        )
        views.setOnClickPendingIntent(R.id.widget_refresh, openTab(context, if (inbox) 1 else 1, refresh = true))
        views.setOnClickPendingIntent(R.id.widget_title, openTab(context, 1))
        return views
    }

    private fun renderRow(
        context: Context,
        convo: JSONObject,
        palette: WidgetPalette,
        showLogos: Boolean,
        kind: String,
        index: Int,
    ): RemoteViews {
        val row = RemoteViews(context.packageName, R.layout.widget_row)
        row.setInt(R.id.widget_row_root, "setBackgroundResource", palette.rowRes)
        val source = convo.optString("source", "sniffies")
        val name = convo.optString("name", "")
        val age = if (convo.has("age") && !convo.isNull("age")) convo.optInt("age") else null
        val title = listOfNotNull(name.takeIf { it.isNotBlank() }, age?.toString()).joinToString(", ")
            .ifBlank { if (source == "grindr") "Grindr user" else "Sniffies user" }
        val online = convo.optBoolean("online", false)

        row.setTextViewText(R.id.row_name_plain, title)
        row.setTextViewText(R.id.row_name_glow, title)
        row.setTextColor(R.id.row_name_plain, palette.text)
        row.setTextColor(R.id.row_name_glow, Color.WHITE)
        row.setViewVisibility(R.id.row_name_plain, if (online) View.GONE else View.VISIBLE)
        row.setViewVisibility(R.id.row_name_glow, if (online) View.VISIBLE else View.GONE)

        val lastAt = convo.optLong("lastAt", 0L)
        row.setTextViewText(
            R.id.row_time,
            if (lastAt > 0L) DateUtils.getRelativeTimeSpanString(
                lastAt, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS, DateUtils.FORMAT_ABBREV_RELATIVE,
            ).toString() else "",
        )
        row.setTextColor(R.id.row_time, palette.muted)

        val preview = convo.optString("preview", "")
        val previewText = when {
            preview.isBlank() -> if (convo.optBoolean("mine", false)) "You sent a message" else "No messages yet"
            convo.optBoolean("mine", false) -> "You: $preview"
            else -> preview
        }
        row.setTextViewText(R.id.row_preview, previewText)
        row.setTextColor(R.id.row_preview, palette.muted)

        if (showLogos) {
            row.setViewVisibility(R.id.row_logo, View.VISIBLE)
            row.setViewVisibility(R.id.row_source_text, View.GONE)
            row.setImageViewResource(
                R.id.row_logo,
                if (source == "grindr") R.drawable.ic_network_grindr else R.drawable.ic_network_sniffies,
            )
        } else {
            row.setViewVisibility(R.id.row_logo, View.GONE)
            row.setViewVisibility(R.id.row_source_text, View.VISIBLE)
            row.setTextViewText(R.id.row_source_text, if (source == "grindr") "Grindr" else "Sniffies")
            row.setTextColor(R.id.row_source_text, palette.accent)
        }

        val unread = convo.optInt("unread", 0)
        if (unread > 0) {
            row.setViewVisibility(R.id.row_unread, View.VISIBLE)
            row.setTextViewText(R.id.row_unread, if (unread > 99) "99+" else unread.toString())
            row.setInt(R.id.row_unread, "setBackgroundResource", palette.badgeRes)
            row.setTextColor(R.id.row_unread, Color.rgb(0x0B, 0x0B, 0x0B))
        } else {
            row.setViewVisibility(R.id.row_unread, View.GONE)
        }

        val avatarFile = convo.optString("avatar", "")
        val bitmap = loadAvatar(context, avatarFile)
        if (bitmap != null) {
            row.setImageViewBitmap(R.id.row_avatar, bitmap)
            row.setViewVisibility(R.id.row_avatar, View.VISIBLE)
            row.setViewVisibility(R.id.row_initial, View.GONE)
        } else {
            row.setViewVisibility(R.id.row_avatar, View.GONE)
            row.setViewVisibility(R.id.row_initial, View.VISIBLE)
            row.setTextViewText(R.id.row_initial, title.take(1).uppercase(Locale.getDefault()))
            row.setTextColor(R.id.row_initial, palette.text)
        }

        val conversationId = convo.optString("id", "")
        val userId = convo.optString("userId", "")
        val intent = openIntent(context) {
            putExtra("widget_open", "chat")
            putExtra("source", source)
            putExtra("conversationId", conversationId)
            putExtra("userId", userId)
            putExtra("name", name)
            putExtra("photo", convo.optString("photo", ""))
        }
        val code = ("${kind}_${conversationId}_$index").hashCode()
        row.setOnClickPendingIntent(R.id.widget_row_root, pending(context, code, intent))
        return row
    }

    private fun renderLogo(context: Context, snap: JSONObject): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_logo)
        val palette = paletteFor(snap.optString("theme", "steel"))
        views.setInt(R.id.widget_root, "setBackgroundResource", palette.bgRes)
        views.setImageViewResource(R.id.widget_logo_image, R.mipmap.ic_launcher)
        // Set text colour on the fixed title child. The views are found by id only where ids exist.
        views.setTextColor(R.id.widget_logo_sub, palette.muted)
        val signedIn = snap.optBoolean("signedIn", false)
        val unread = snap.optInt("unreadTotal", 0)
        views.setTextViewText(
            R.id.widget_logo_sub,
            when {
                !signedIn -> "Tap to sign in"
                unread > 0 -> "$unread unread"
                else -> "Tap to open"
            },
        )
        views.setOnClickPendingIntent(R.id.widget_root, openTab(context, if (unread > 0) 1 else 0))
        return views
    }

    private fun renderRecap(context: Context, snap: JSONObject): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_recap)
        val palette = paletteFor(snap.optString("theme", "steel"))
        val stats = snap.optJSONObject("stats") ?: JSONObject()
        views.setInt(R.id.widget_root, "setBackgroundResource", palette.bgRes)
        views.setTextViewText(R.id.widget_title, "Recap")
        views.setTextColor(R.id.widget_title, palette.text)
        views.setTextColor(R.id.widget_refresh, palette.accent)
        views.setTextColor(R.id.recap_line1, palette.text)
        views.setTextColor(R.id.recap_line2, palette.text)
        views.setTextColor(R.id.recap_line3, palette.text)
        views.setTextColor(R.id.recap_line4, palette.text)
        views.setTextColor(R.id.recap_line5, palette.muted)
        views.setTextColor(R.id.widget_footer, palette.muted)

        val signedIn = snap.optBoolean("signedIn", false)
        if (!signedIn) {
            views.setTextViewText(R.id.recap_line1, "Sign in to see your recap")
            views.setTextViewText(R.id.recap_line2, "")
            views.setTextViewText(R.id.recap_line3, "")
            views.setTextViewText(R.id.recap_line4, "")
            views.setTextViewText(R.id.recap_line5, "")
            views.setTextViewText(R.id.widget_footer, "Tap to open OpenGriffies")
        } else {
            val messagers = stats.optInt("messagers", 0)
            val totalChats = stats.optInt("totalChats", 0)
            val unread = stats.optInt("unread", 0)
            val unreadChats = stats.optInt("unreadChats", 0)
            val online = stats.optInt("online", 0)
            val grid = stats.optInt("grid", 0)
            val viewsTotal = stats.optInt("views", 0)
            val grindrIn = stats.optBoolean("grindrSignedIn", false)
            val sniffiesIn = stats.optBoolean("sniffiesSignedIn", false)
            views.setTextViewText(R.id.recap_line1, "$messagers ${if (messagers == 1) "person" else "people"} · $totalChats ${if (totalChats == 1) "chat" else "chats"}")
            views.setTextViewText(R.id.recap_line2, "$unread unread · $unreadChats ${if (unreadChats == 1) "chat" else "chats"} waiting")
            views.setTextViewText(R.id.recap_line3, "$online online now · $grid on the grid")
            views.setTextViewText(
                R.id.recap_line4,
                when {
                    grindrIn -> "$viewsTotal recent Grindr views"
                    sniffiesIn -> "Sniffies signed in · Grindr off"
                    else -> "No network signed in"
                },
            )
            views.setTextViewText(
                R.id.recap_line5,
                "Sniffies ${if (sniffiesIn) "on" else "off"} · Grindr ${if (grindrIn) "on" else "off"} · Away AI ${if (stats.optBoolean("away", false)) "on" else "off"}",
            )
            views.setTextViewText(R.id.widget_footer, "Updated ${timeText(snap.optLong("updatedAt", 0L))} · tap to open")
        }
        views.setOnClickPendingIntent(R.id.widget_refresh, openTab(context, 1, refresh = true))
        views.setOnClickPendingIntent(R.id.widget_root, openTab(context, 1))
        return views
    }

    private fun loadAvatar(context: Context, fileName: String): Bitmap? {
        if (fileName.isBlank()) return null
        val file = File(WidgetSync.avatarDir(context), fileName)
        if (!file.exists()) return null
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, bounds)
            var sample = 1
            val target = 96
            while (bounds.outWidth / (sample * 2) >= target && bounds.outHeight / (sample * 2) >= target) sample *= 2
            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
            val decoded = BitmapFactory.decodeFile(file.path, opts) ?: return null
            val side = minOf(decoded.width, decoded.height)
            val square = Bitmap.createBitmap(decoded, (decoded.width - side) / 2, (decoded.height - side) / 2, side, side)
            val scaled = Bitmap.createScaledBitmap(square, target, target, true)
            if (square !== decoded) decoded.recycle()
            scaled
        } catch (e: Exception) {
            null
        }
    }

    fun timeText(at: Long): String {
        if (at <= 0L) return "--:--"
        return SimpleDateFormat("h:mm a", Locale.getDefault()).format(Date(at))
    }
}
