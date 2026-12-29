package website.ctrlaltorion.opengriffies

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * Keeps opengriffies polling in the background when "Stay active in the background"
 * is on. Android requires a small ongoing notification for this.
 */
class KeepAliveService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private lateinit var model: AppModel

    override fun onCreate() {
        super.onCreate()
        createChannel()
        model = AppState.model(applicationContext)
        startInForeground()
        scope.launch {
            while (isActive) {
                delay(15_000)
                if (!AppState.foreground) {
                    try {
                        model.pollInboxNow()
                    } catch (e: Exception) {
                        // A failed poll is normal when the network is down. Try again next tick.
                    }
                }
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            getSharedPreferences("opengriffies", Context.MODE_PRIVATE).edit().putBoolean("backgroundActive", false).apply()
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createChannel() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL) != null) return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Background polling", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shown while OpenGriffies stays active in the background."
                setShowBadge(false)
            },
        )
    }

    private fun startInForeground() {
        val open = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPending = PendingIntent.getActivity(
            this, 7001, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val stop = PendingIntent.getService(
            this,
            7002,
            Intent(this, KeepAliveService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_opengriffies)
            .setContentTitle("OpenGriffies is staying active")
            .setContentText("Message alerts and widgets are on. Tap to open.")
            .setOngoing(true)
            .setContentIntent(openPending)
            .addAction(Notification.Action.Builder(null, "Stop", stop).build())
            .build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    companion object {
        private const val CHANNEL = "opengriffies_background"
        private const val NOTIFICATION_ID = 7000
        private const val ACTION_STOP = "website.ctrlaltorion.opengriffies.STOP_BACKGROUND"

        /** Start or stop the keeper to match the setting and sign-in state. */
        fun sync(context: Context, model: AppModel) {
            val intent = Intent(context, KeepAliveService::class.java)
            if (model.backgroundActive && model.signedInAnywhere) {
                try {
                    context.startForegroundService(intent)
                } catch (e: Exception) {
                    // Some ROMs block this start. The in-app polling still works.
                }
            } else {
                context.stopService(intent)
            }
        }
    }
}
