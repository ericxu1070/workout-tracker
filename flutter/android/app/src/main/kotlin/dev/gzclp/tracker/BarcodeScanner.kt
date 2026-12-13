package dev.gzclp.tracker

import android.content.Context
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Google's code scanner for `lib/food/scanner.dart`: it reads the code in Play services' own screen, so the app needs no camera
 * permission. `scan` answers `{raw, upcE}`, null when cancelled, or the error `cannot_start`.
 */
object BarcodeScanner {
    const val CHANNEL = "dev.gzclp.tracker/barcode"

    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "scan") return@setMethodCallHandler result.notImplemented()
            val options = GmsBarcodeScannerOptions.Builder()
                .setBarcodeFormats(Barcode.FORMAT_EAN_13, Barcode.FORMAT_EAN_8, Barcode.FORMAT_UPC_A, Barcode.FORMAT_UPC_E)
                .build()
            val task = runCatching { GmsBarcodeScanning.getClient(context, options).startScan() }
                .getOrElse { return@setMethodCallHandler result.error("cannot_start", it.message, null) }
            task.addOnSuccessListener { b -> result.success(mapOf("raw" to b.rawValue.orEmpty(), "upcE" to (b.format == Barcode.FORMAT_UPC_E))) }
                .addOnCanceledListener { result.success(null) }
                .addOnFailureListener { result.error("cannot_start", it.message, null) }
        }
    }
}
