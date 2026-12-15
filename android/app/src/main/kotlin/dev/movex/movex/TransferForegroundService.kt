package dev.movex.movex

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

class TransferForegroundService : Service() {

    companion object {
        const val CHANNEL_ID = "movex_transfers"
        const val NOTIFICATION_ID = 45846
        const val ACTION_UPDATE = "dev.movex.movex.ACTION_UPDATE"
        const val ACTION_STOP = "dev.movex.movex.ACTION_STOP"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_PROGRESS = "progress"
        const val EXTRA_MAX = "max"

        @Volatile
        private var isServiceRunning = false

        fun startOrUpdate(
            context: Context,
            title: String,
            body: String,
            progress: Int = 0,
            max: Int = 0
        ) {
            if (isServiceRunning) {
                try {
                    val manager = context.getSystemService(NotificationManager::class.java)
                    val notification = buildNotificationForContext(context, title, body, progress, max)
                    manager?.notify(NOTIFICATION_ID, notification)
                    return
                } catch (_: Exception) {
                    // Fall through to service start if notification update fails.
                }
            }

            val intent = Intent(context, TransferForegroundService::class.java).apply {
                action = ACTION_UPDATE
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
                putExtra(EXTRA_PROGRESS, progress)
                putExtra(EXTRA_MAX, max)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {
                // Avoid BackgroundServiceStartNotAllowedException on Android 12+.
            }
        }

        fun stop(context: Context) {
            isServiceRunning = false
            try {
                context.stopService(Intent(context, TransferForegroundService::class.java))
            } catch (_: Exception) {
                // Safe no-op if service already stopped.
            }
        }

        @Suppress("DEPRECATION")
        private fun buildNotificationForContext(
            context: Context,
            title: String,
            body: String,
            progress: Int,
            max: Int
        ): Notification {
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_ID)
            } else {
                Notification.Builder(context)
            }
            builder.setContentTitle(title)
                .setContentText(body)
                .setSmallIcon(android.R.drawable.stat_sys_upload)
                .setOngoing(true)
                .setOnlyAlertOnce(true)

            if (max > 0) {
                builder.setProgress(max, progress.coerceIn(0, max), false)
            }
            return builder.build()
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
    }

    override fun onDestroy() {
        isServiceRunning = false
        super.onDestroy()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            isServiceRunning = false
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
            stopSelf()
            return START_NOT_STICKY
        }

        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "Movex Transfer"
        val body = intent?.getStringExtra(EXTRA_BODY) ?: "Transferring files..."
        val progress = intent?.getIntExtra(EXTRA_PROGRESS, 0) ?: 0
        val max = intent?.getIntExtra(EXTRA_MAX, 0) ?: 0

        val notification = buildNotificationForContext(this, title, body, progress, max)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        isServiceRunning = true
        return START_NOT_STICKY
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Movex Transfers",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Live progress for Movex local file transfers"
            }
            manager?.createNotificationChannel(channel)
        }
    }
}
