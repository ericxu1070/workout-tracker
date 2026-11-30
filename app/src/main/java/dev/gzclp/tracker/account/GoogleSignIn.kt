package dev.gzclp.tracker.account

import android.app.Activity
import android.content.Context
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import dev.gzclp.tracker.BuildConfig
import java.security.MessageDigest
import java.security.SecureRandom

/** A Google ID token, requested with the SHA-256 of [nonce]; Supabase checks one against the other. */
data class GoogleId(val idToken: String, val nonce: String)

/** The user backed out of Google's sheet: not an error, nothing to say. */
class SignInCancelled : AccountException("Cancelled")

/** Sign in with Google through Credential Manager (README, Google sign-in, step 6). */
object GoogleSignIn {
    /** Google's account sheet over [activity]; throws [SignInCancelled] when the user backs out. */
    suspend fun request(activity: Activity): GoogleId {
        val nonce = ByteArray(32).also(SecureRandom()::nextBytes).joinToString("") { "%02x".format(it) }
        val hashed = sha256(nonce)
        val manager = CredentialManager.create(activity)
        val result = try {
            try {
                manager.getCredential(activity, GetCredentialRequest(listOf(GetGoogleIdOption.Builder().setFilterByAuthorizedAccounts(false).setServerClientId(BuildConfig.GOOGLE_CLIENT_ID).setNonce(hashed).build())))
            } catch (e: NoCredentialException) {
                // No Google account on the phone yet: the full Sign in with Google screen lets one be added.
                manager.getCredential(activity, GetCredentialRequest(listOf(GetSignInWithGoogleOption.Builder(BuildConfig.GOOGLE_CLIENT_ID).setNonce(hashed).build())))
            }
        } catch (e: GetCredentialCancellationException) {
            throw SignInCancelled()
        }
        val c = result.credential
        check(c is CustomCredential && c.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) { "Google sent no ID token" }
        return GoogleId(GoogleIdTokenCredential.createFrom(c.data).idToken, nonce)
    }

    /** After signing out, so the next sign-in asks which account rather than picking the last one. */
    suspend fun forget(context: Context) {
        runCatching { CredentialManager.create(context).clearCredentialState(ClearCredentialStateRequest()) }
    }

    /** Lowercase hex, as Supabase hashes the raw nonce to compare with the token's. */
    fun sha256(s: String): String = MessageDigest.getInstance("SHA-256").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }
}
