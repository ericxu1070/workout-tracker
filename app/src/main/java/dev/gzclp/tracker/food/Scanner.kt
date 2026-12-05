package dev.gzclp.tracker.food

import android.content.Context
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning

/** What the barcode scanner came back with. */
sealed interface ScanResult {
    data class Code(val digits: String) : ScanResult
    data object Cancelled : ScanResult
    /** Play services could not open the scanner: missing, out of date, or still downloading it. */
    data object CannotStart : ScanResult
}

/** Google's code scanner, which reads the code in Play services' own screen, so the app needs no camera permission. */
object Scanner {
    /** Opens the scanner and hands [done] what it read, on the main thread. */
    fun scan(context: Context, done: (ScanResult) -> Unit) {
        val options = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(Barcode.FORMAT_EAN_13, Barcode.FORMAT_EAN_8, Barcode.FORMAT_UPC_A, Barcode.FORMAT_UPC_E)
            .build()
        val task = runCatching { GmsBarcodeScanning.getClient(context, options).startScan() }.getOrElse { return done(ScanResult.CannotStart) }
        task.addOnSuccessListener { b -> done(ScanResult.Code(digits(b.rawValue.orEmpty(), b.format == Barcode.FORMAT_UPC_E))) }
            .addOnCanceledListener { done(ScanResult.Cancelled) }
            .addOnFailureListener { done(ScanResult.CannotStart) }
    }

    /** The digits Open Food Facts files [raw] under: a UPC-E code is the short form of a UPC-A one, which is what it knows. */
    fun digits(raw: String, upcE: Boolean): String = if (upcE && raw.length == 8 && raw.all { it in '0'..'9' }) upcA(raw) else raw

    /** Expands the 8-digit UPC-E [e] (number system, six digits, check digit) to its 12-digit UPC-A. */
    fun upcA(e: String): String {
        val d = e.substring(1, 7)
        val body = when (d[5]) {
            '0', '1', '2' -> d.substring(0, 2) + d[5] + "0000" + d.substring(2, 5)
            '3' -> d.substring(0, 3) + "00000" + d.substring(3, 5)
            '4' -> d.substring(0, 4) + "00000" + d[4]
            else -> d.substring(0, 5) + "0000" + d[5]
        }
        return e[0] + body + e[7]
    }
}
