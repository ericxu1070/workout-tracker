package dev.gzclp.tracker.account

import android.os.Handler
import android.os.Looper
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import dev.gzclp.tracker.AppModel

/**
 * Firebase Cloud Messaging's way in: a new token goes to the server, and a push becomes a notification, or, when its screen is in
 * front, a fresh read of that screen. Firebase starts here too, for a push that wakes the app from nothing.
 */
class PushService : FirebaseMessagingService() {
    private val main = Handler(Looper.getMainLooper())

    override fun onCreate() {
        Push.start(applicationContext)
        super.onCreate()
    }

    override fun onNewToken(token: String) {
        if (Push.on) main.post { AppModel.get(applicationContext).account.registerPush(token) }
    }

    override fun onMessageReceived(message: RemoteMessage) {
        val me = Account.userId(getSharedPreferences(Account.FILE, MODE_PRIVATE))
        val note = Push.note(message.data, me) ?: return
        if (Push.refreshes(note)) main.post { AppModel.get(applicationContext).account.reload() } else Push.post(applicationContext, note)
    }
}
