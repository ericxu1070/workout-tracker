package dev.gzclp.tracker

import android.content.Context
import android.graphics.PointF
import android.net.Uri
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetectorOptions
import com.google.mlkit.vision.face.FaceLandmark
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.PoseLandmark
import com.google.mlkit.vision.pose.defaults.PoseDetectorOptions
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * ML Kit's bundled pose and face detectors for `lib/account/landmarks.dart`, on the phone. `find` reads the photo at `path` and
 * answers each landmark as `[x, y, confidence]`, from 0 to 1 across and down the photo upright, or an empty map when it shows no
 * one: the body's, or with `face` the largest face's eyes. Left is the person's own left; ML Kit's face detector names the eyes from
 * the viewer's side.
 */
object Landmarks {
    const val CHANNEL = "dev.gzclp.tracker/landmarks"

    private val BODY = mapOf(
        "leftEar" to PoseLandmark.LEFT_EAR,
        "rightEar" to PoseLandmark.RIGHT_EAR,
        "leftShoulder" to PoseLandmark.LEFT_SHOULDER,
        "rightShoulder" to PoseLandmark.RIGHT_SHOULDER,
        "leftHip" to PoseLandmark.LEFT_HIP,
        "rightHip" to PoseLandmark.RIGHT_HIP,
        "leftAnkle" to PoseLandmark.LEFT_ANKLE,
        "rightAnkle" to PoseLandmark.RIGHT_ANKLE,
    )
    private val EYES = mapOf("leftEye" to FaceLandmark.RIGHT_EYE, "rightEye" to FaceLandmark.LEFT_EYE)

    private val poses by lazy {
        PoseDetection.getClient(
            PoseDetectorOptions.Builder()
                .setDetectorMode(PoseDetectorOptions.SINGLE_IMAGE_MODE)
                .setPreferredHardwareConfigs(PoseDetectorOptions.CPU)
                .build(),
        )
    }
    private val faces by lazy {
        FaceDetection.getClient(
            FaceDetectorOptions.Builder()
                .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_ACCURATE)
                .setLandmarkMode(FaceDetectorOptions.LANDMARK_MODE_ALL)
                .build(),
        )
    }

    /** Blocks while it reads, so it runs off the main thread. */
    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "find") return result.notImplemented()
        try {
            val image = InputImage.fromFilePath(context, Uri.fromFile(File(call.argument<String>("path")!!)))
            result.success(if (call.argument<Boolean>("face") == true) eyes(image) else body(image))
        } catch (e: Exception) {
            result.error(e.javaClass.simpleName, e.message, null)
        } catch (e: OutOfMemoryError) {
            result.success(emptyMap<String, List<Double>>())
        }
    }

    private fun body(image: InputImage): Map<String, List<Double>> {
        val pose = Tasks.await(poses.process(image))
        return BODY.mapNotNull { (name, type) ->
            pose.getPoseLandmark(type)?.let { name to at(image, it.position, it.inFrameLikelihood) }
        }.toMap()
    }

    private fun eyes(image: InputImage): Map<String, List<Double>> {
        val face = Tasks.await(faces.process(image)).maxByOrNull { it.boundingBox.width() } ?: return emptyMap()
        return EYES.mapNotNull { (name, type) -> face.getLandmark(type)?.let { name to at(image, it.position, 1f) } }.toMap()
    }

    /** ML Kit's points are on the upright photo, whose sides [image] gives before its turn. */
    private fun at(image: InputImage, p: PointF, sure: Float): List<Double> {
        val turned = image.rotationDegrees % 180 != 0
        val width = if (turned) image.height else image.width
        val height = if (turned) image.width else image.height
        return listOf(p.x.toDouble() / width, p.y.toDouble() / height, sure.toDouble())
    }
}
