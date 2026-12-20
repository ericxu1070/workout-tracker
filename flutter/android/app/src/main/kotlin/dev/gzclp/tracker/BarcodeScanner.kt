package dev.gzclp.tracker

import android.content.Context
import android.util.Log
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Google's code scanner for `lib/food/scanner.dart`: it reads the code in Play services' own screen, so the app needs no camera
 * permission. `scan` reads the food formats, or the [FORMATS] named in its argument, and answers `{raw, upcE, format}`, null when
 * cancelled, or the error `cannot_start`.
 */
object BarcodeScanner {
    const val CHANNEL = "dev.gzclp.tracker/barcode"

    val FORMATS = mapOf(
        "code128" to Barcode.FORMAT_CODE_128,
        "code39" to Barcode.FORMAT_CODE_39,
        "ean13" to Barcode.FORMAT_EAN_13,
        "qr" to Barcode.FORMAT_QR_CODE,
        "pdf417" to Barcode.FORMAT_PDF417,
    )

    private val FOOD = listOf(Barcode.FORMAT_EAN_13, Barcode.FORMAT_EAN_8, Barcode.FORMAT_UPC_A, Barcode.FORMAT_UPC_E)

    fun formats(names: Any?): List<Int> = (names as? List<*>)?.mapNotNull { FORMATS[it] }?.ifEmpty { null } ?: FOOD

    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "scan") return@setMethodCallHandler result.notImplemented()
            val wanted = formats(call.arguments)
            val options = GmsBarcodeScannerOptions.Builder()
                .setBarcodeFormats(wanted.first(), *wanted.drop(1).toIntArray())
                .build()
            val task = runCatching { GmsBarcodeScanning.getClient(context, options).startScan() }
                .getOrElse { return@setMethodCallHandler cannotStart(result, it) }
            task.addOnSuccessListener { b ->
                result.success(
                    mapOf(
                        "raw" to b.rawValue.orEmpty(),
                        "upcE" to (b.format == Barcode.FORMAT_UPC_E),
                        "format" to FORMATS.entries.firstOrNull { it.value == b.format }?.key,
                    ),
                )
            }
                .addOnCanceledListener { result.success(null) }
                .addOnFailureListener { cannotStart(result, it) }
        }
    }

    private fun cannotStart(result: MethodChannel.Result, e: Throwable) {
        Log.w("BarcodeScanner", "The scanner could not start", e)
        result.error("cannot_start", "${e.javaClass.name}: ${e.message}", null)
    }
}
