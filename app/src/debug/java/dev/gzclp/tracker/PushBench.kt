package dev.gzclp.tracker

import android.app.Activity
import android.os.Bundle
import dev.gzclp.tracker.account.Account
import dev.gzclp.tracker.account.Push

/**
 * Shows a push as the phone would, without Firebase, to the user signed in (see AccountBench): for trying notifications on an emulator.
 * adb shell am start -n dev.gzclp.tracker.debug/dev.gzclp.tracker.PushBench --es type friend_request --es name Ben --es user <uuid>
 *   Challenges take --es challenge <uuid>, and --es mine true --es place 2 --es of 4 as the server sends them.
 */
class PushBench : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val me = Account.userId(getSharedPreferences(Account.FILE, MODE_PRIVATE))
        val extras = intent.extras
        val data = extras?.keySet()?.associateWith { extras.getString(it).orEmpty() }.orEmpty() + ("to" to me.orEmpty())
        Push.note(data, me)?.let { Push.post(this, it) }
        finish()
    }
}
