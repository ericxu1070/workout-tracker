package dev.gzclp.tracker

import android.app.Activity
import android.os.CancellationSignal
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.exceptions.ClearCredentialException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest
import java.security.SecureRandom

/**
 * Sign in with Google through Credential Manager for `lib/account/google_sign_in.dart`, the Kotlin app's `account/GoogleSignIn.kt`
 * flow: a random nonce whose SHA-256 goes to Google, the account sheet first, then the full Sign in with Google screen when the phone
 * has no account to offer. `request` (the web client id) answers `{idToken, nonce}`, or the error `cancelled` or `failed`; `forget`
 * clears the account choice after a sign-out.
 */
object GoogleSignIn {
    const val CHANNEL = "dev.gzclp.tracker/google_sign_in"

    private var cancel: (() -> Unit)? = null

    /** Android closed Google's sheet to show the app, and Credential Manager never answers for a sheet closed that way. */
    fun closed() {
        cancel?.invoke()
        cancel = null
    }

    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "request" -> request(activity, call.arguments as String, result)
                "forget" -> CredentialManager.create(activity).clearCredentialStateAsync(
                    ClearCredentialStateRequest(), CancellationSignal(), activity.mainExecutor,
                    object : CredentialManagerCallback<Void?, ClearCredentialException> {
                        override fun onResult(result: Void?) = Unit
                        override fun onError(e: ClearCredentialException) = Unit
                    },
                ).also { result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun request(activity: Activity, clientId: String, result: MethodChannel.Result) {
        val nonce = ByteArray(32).also(SecureRandom()::nextBytes).joinToString("") { "%02x".format(it) }
        val hashed = sha256(nonce)
        val manager = CredentialManager.create(activity)
        var waiting = true
        cancel = {
            waiting = false
            result.error("cancelled", null, null)
        }
        fun ask(request: GetCredentialRequest, fallback: GetCredentialRequest?): Unit = manager.getCredentialAsync(
            activity, request, CancellationSignal(), activity.mainExecutor,
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(response: GetCredentialResponse) {
                    if (!waiting) return
                    cancel = null
                    val c = response.credential
                    if (c is CustomCredential && c.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
                        result.success(mapOf("idToken" to GoogleIdTokenCredential.createFrom(c.data).idToken, "nonce" to nonce))
                    } else {
                        result.error("failed", "Google sent no ID token", null)
                    }
                }

                override fun onError(e: GetCredentialException) {
                    if (!waiting) return
                    if (e is NoCredentialException && fallback != null) return ask(fallback, null)
                    cancel = null
                    when {
                        e is GetCredentialCancellationException -> result.error("cancelled", null, null)
                        else -> result.error("failed", e.javaClass.simpleName, null)
                    }
                }
            },
        )
        ask(
            GetCredentialRequest(listOf(GetGoogleIdOption.Builder().setFilterByAuthorizedAccounts(false).setServerClientId(clientId).setNonce(hashed).build())),
            GetCredentialRequest(listOf(GetSignInWithGoogleOption.Builder(clientId).setNonce(hashed).build())),
        )
    }

    private fun sha256(s: String): String = MessageDigest.getInstance("SHA-256").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }
}
