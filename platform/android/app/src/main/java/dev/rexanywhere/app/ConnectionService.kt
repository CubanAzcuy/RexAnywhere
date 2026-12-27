package dev.rexanywhere.app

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
import android.util.Log

/**
 * Keeps the process alive while the app is behind others, so that Swift's connection to the Rex server stays up. It does no networking
 * itself. It is started while the app is in front, as Android demands, and runs until Swift or the person ends it.
 */
class ConnectionService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val status = intent?.getStringExtra(STATUS)
        if (intent?.action == DISCONNECT || status == null) {
            if (intent?.action == DISCONNECT) Alerts.disconnected.send(true)
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        } else if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, notification(this, status), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, notification(this, status))
        }
        // Without the app there is no connection to keep: not started again by itself.
        return START_NOT_STICKY
    }

    companion object {
        private const val ID = 2
        private const val CHANNEL = "connection"
        private const val STATUS = "status"
        private const val DISCONNECT = "dev.rexanywhere.app.DISCONNECT"

        /** Starts or updates the service with `status` as its notification's title, or ends it with null. */
        fun keep(context: Context, status: String?) {
            val service = Intent(context, ConnectionService::class.java)
            val manager = context.getSystemService(NotificationManager::class.java)
            if (status == null) {
                context.stopService(service)
            } else if (manager.areNotificationsEnabled()) {            // without them there is nothing it could tell
                try {
                    context.startForegroundService(service.putExtra(STATUS, status))
                } catch (refused: IllegalStateException) {             // from the background, when it isn't running yet
                    Log.w("RexAnywhere", "The connection's service did not start", refused)
                }
            }
        }

        private fun notification(context: Context, status: String): Notification {
            context.getSystemService(NotificationManager::class.java)
                .createNotificationChannel(NotificationChannel(CHANNEL, "Connection", NotificationManager.IMPORTANCE_LOW))
            val disconnect = PendingIntent.getService(context, 0, Intent(context, ConnectionService::class.java).setAction(DISCONNECT),
                PendingIntent.FLAG_IMMUTABLE)
            val builder = Notification.Builder(context, CHANNEL).setSmallIcon(R.drawable.ic_notification).setContentTitle(status)
                .setOngoing(true).setOnlyAlertOnce(true).setGroup(CHANNEL)          // not in the alerts' bundle
                .addAction(Notification.Action.Builder(null, "Disconnect", disconnect).build())
            context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
                builder.setContentIntent(PendingIntent.getActivity(context, 1, it, PendingIntent.FLAG_IMMUTABLE))
            }
            if (Build.VERSION.SDK_INT >= 31) builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            return builder.build()
        }
    }
}
