package dev.gzclp.tracker

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network as AndroidNetwork
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Tells `lib/app/network.dart` each time a default network becomes available, as the Kotlin app's `AccountModel` callback hears it,
 * so a backup waiting on the connection tries again with no tap needed. [register] returns what [unregister] takes.
 */
object Network {
    const val CHANNEL = "dev.gzclp.tracker/network"

    fun register(context: Context, messenger: BinaryMessenger): ConnectivityManager.NetworkCallback {
        val channel = MethodChannel(messenger, CHANNEL)
        val main = Handler(Looper.getMainLooper())
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: AndroidNetwork) {
                main.post { channel.invokeMethod("available", null) }
            }
        }
        runCatching { context.getSystemService(ConnectivityManager::class.java)?.registerDefaultNetworkCallback(callback) }
        return callback
    }

    fun unregister(context: Context, callback: ConnectivityManager.NetworkCallback) {
        runCatching { context.getSystemService(ConnectivityManager::class.java)?.unregisterNetworkCallback(callback) }
    }
}
