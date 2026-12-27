package dev.rexanywhere.app

import android.app.Activity
import android.app.Application
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import dev.swiftmultiplatform.platform.AndroidCapabilityDispatcher
import dev.swiftmultiplatform.platform.AndroidCapabilityPlugin
import dev.swiftmultiplatform.platform.AndroidStreamHub

/** What goes from Android to Swift: a tapped alert's terminal, and "Disconnect". One that happens before Swift listens waits. */
class Waiting<T> {
    private val waiting = ArrayList<T>()
    private var listener: ((Any?) -> Unit)? = null

    fun send(value: T) {
        val now = listener
        if (now == null) waiting.add(value) else now(value)
    }

    fun listen(emit: (Any?) -> Unit): () -> Unit {
        listener = emit
        waiting.forEach { emit(it) }
        waiting.clear()
        return { if (listener === emit) listener = null }
    }
}

/** The notifications about terminals; Swift's half is `PlatformAlertSystem`. */
object Alerts {
    private const val TERMINAL = "rexanywhere.terminal"
    private const val CHANNEL = "waiting"
    private const val ID = 1                    // the terminal's id is the tag
    val opened = Waiting<String>()
    val disconnected = Waiting<Boolean>()

    /** Takes the terminal out of the intents that activities get: from a tap on an alert, or `am start --es rexanywhere.terminal ID`. */
    fun watch(application: Application) = application.registerActivityLifecycleCallbacks(ActivityIntents)

    fun take(intent: Intent) {
        val terminal = intent.getStringExtra(TERMINAL) ?: return
        intent.removeExtra(TERMINAL)
        opened.send(terminal)
    }

    private fun manager(context: Context) = context.getSystemService(NotificationManager::class.java)

    fun post(context: Context, terminal: String, title: String, text: String, sub: String) {
        val manager = manager(context)
        if (!manager.areNotificationsEnabled()) return
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Waiting for you", NotificationManager.IMPORTANCE_DEFAULT))
        val builder = Notification.Builder(context, CHANNEL).setSmallIcon(R.drawable.ic_notification).setContentTitle(title)
            .setContentText(text).setStyle(Notification.BigTextStyle().bigText(text)).setAutoCancel(true)
        if (sub.isNotEmpty()) builder.setSubText(sub)
        context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
            // The data keeps one terminal's intent apart from another's.
            it.setData(Uri.fromParts("rexanywhere", terminal, null)).putExtra(TERMINAL, terminal)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            builder.setContentIntent(PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        }
        manager.notify(terminal, ID, builder.build())
    }

    fun cancel(context: Context, terminal: String) = manager(context).cancel(terminal, ID)

    fun cancelAll(context: Context) = manager(context).activeNotifications
        .filter { it.notification.channelId == CHANNEL }
        .forEach { manager(context).cancel(it.tag, it.id) }
}

private object ActivityIntents : Application.ActivityLifecycleCallbacks {
    override fun onActivityCreated(activity: Activity, state: Bundle?) {
        if (activity !is ComponentActivity) return
        // Coming back from the list of recent apps gives the old intent again.
        if (activity.intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) Alerts.take(activity.intent)
        activity.addOnNewIntentListener { Alerts.take(it) }
    }
    override fun onActivityStarted(activity: Activity) {}
    override fun onActivityResumed(activity: Activity) {}
    override fun onActivityPaused(activity: Activity) {}
    override fun onActivityStopped(activity: Activity) {}
    override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) {}
    override fun onActivityDestroyed(activity: Activity) {}
}

class AlertsPlugin : AndroidCapabilityPlugin {
    override fun registerCapabilities(dispatcher: AndroidCapabilityDispatcher) {
        dispatcher.capability("rexanywhere.alerts.post") {
            Alerts.post(it.context, it.field("id"), it.field("title"), it.field("text"), it.field("sub"))
            it.success()
        }
        dispatcher.capability("rexanywhere.alerts.cancel") {
            Alerts.cancel(it.context, it.input as String)
            it.success()
        }
        dispatcher.capability("rexanywhere.alerts.cancelAll") {
            Alerts.cancelAll(it.context)
            it.success()
        }
        dispatcher.capability("rexanywhere.alerts.connection") {
            ConnectionService.keep(it.context, it.input as String?)
            it.success()
        }
    }

    override fun registerStreams(streamHub: AndroidStreamHub) {
        streamHub.stream("rexanywhere.alerts.open") { _, _, emit -> Alerts.opened.listen(emit) }
        streamHub.stream("rexanywhere.alerts.disconnect") { _, _, emit -> Alerts.disconnected.listen(emit) }
    }
}
