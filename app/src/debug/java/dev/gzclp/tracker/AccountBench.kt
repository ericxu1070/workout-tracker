package dev.gzclp.tracker

import android.app.Activity
import android.os.Bundle
import dev.gzclp.tracker.account.Session

/**
 * Signs the debug app in as a user of the local Supabase stack, with a session minted from the stack's JWT secret, so the
 * account can be tried on an emulator without Google. Give the access token a far expiry: the refresh token is made up.
 * adb shell am start -n dev.gzclp.tracker.debug/dev.gzclp.tracker.AccountBench --es access <jwt> --es user <uuid> --es email a@b.c
 *   --es name 'Sam Lifter' --el expires <epoch seconds>
 */
class AccountBench : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val i = intent
        val model = AppModel.get(this).account
        model.account.adopt(
            Session(
                access = i.getStringExtra("access") ?: error("--es access <jwt>"),
                refresh = i.getStringExtra("refresh") ?: "none",
                expiresAt = i.getLongExtra("expires", System.currentTimeMillis() / 1000 + 365L * 24 * 3600),
                userId = i.getStringExtra("user") ?: error("--es user <uuid>"),
                email = i.getStringExtra("email"),
                name = i.getStringExtra("name"),
            ),
        )
        model.refresh()
        finish()
    }
}
