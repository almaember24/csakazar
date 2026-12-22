package com.atlasar.arcore

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.Image
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.google.ar.core.Anchor
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Camera
import com.google.ar.core.Config
import com.google.ar.core.Frame
import com.google.ar.core.Plane
import com.google.ar.core.Pose
import com.google.ar.core.Session
import com.google.ar.core.TrackingFailureReason
import com.google.ar.core.TrackingState
import com.google.ar.core.exceptions.CameraNotAvailableException
import com.google.ar.core.exceptions.UnavailableApkTooOldException
import com.google.ar.core.exceptions.UnavailableArcoreNotInstalledException
import com.google.ar.core.exceptions.UnavailableDeviceNotCompatibleException
import com.google.ar.core.exceptions.UnavailableSdkTooOldException
import com.google.ar.core.exceptions.UnavailableUserDeclinedInstallationException
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.roundToInt

/**
 * ATLAS AR — ARCore native plugin (Godot Android plugin v2).
 *
 * Exposes the PlatformAR interface to GDScript as the "AtlasARCore" singleton:
 *   initialize_ar(), start_camera(), stop_camera(), get_camera_frame(),
 *   get_device_pose(), get_tracking_state(), get_detected_planes(),
 *   get_camera_intrinsics(), get_platform_info(), get_capabilities()
 *
 * Design notes:
 *  - ARCore owns the camera. Each frame is converted from YUV_420_888 to a
 *    small RGBA byte buffer (default 320 px wide) that GDScript uploads into an
 *    ImageTexture for camera passthrough and passes to AtlasVision for AI.
 *  - All result values use plain Godot types (Dictionary / Array / float[] /
 *    PackedByteArray) so there is no JNI object-type friction with GDScript.
 *  - The camera image is processed on device only. Nothing is uploaded or saved.
 */
class AtlasARCorePlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private const val TAG = "AtlasARCore"
        private const val REQUEST_CAMERA_PERMISSION = 0xA7A5
        const val DEFAULT_FRAME_WIDTH = 320
        // Mirror AtlasConstants.TrackingState / AtlasConstants.ARInitResult in GDScript.
        const val TRACKING_UNAVAILABLE = 0
        const val TRACKING_LIMITED = 1
        const val TRACKING_TRACKING = 2
        const val AR_OK = 0
        const val AR_UNSUPPORTED = 1
        const val AR_PERMISSION_PENDING = 2
        const val AR_CAMERA_FAILURE = 3
        const val AR_UNKNOWN_ERROR = 4
    }

    private var session: Session? = null
    private var cameraRunning = AtomicBoolean(false)
    private var workerThread: HandlerThread? = null
    private var workerHandler: Handler? = null
    private var permissionGranted = false
    private var installRequested = false
    private var lastTrackingState = TRACKING_UNAVAILABLE
    private var lastError = ""
    private var frameWidth = DEFAULT_FRAME_WIDTH
    private var frameHeight = 240
    private var frameTimestampNs = 0L
    private var cameraFps = 0.0

    @Volatile private var latestRgba: ByteArray = ByteArray(0)
    @Volatile private var latestWidth = 0
    @Volatile private var latestHeight = 0
    @Volatile private var latestFrameTimestampNs = 0L
    @Volatile private var latestFps = 0.0
    @Volatile private var latestPoseValid = false
    @Volatile private var latestPos = floatArrayOf(0f, 0f, 0f)
    @Volatile private var latestRot = floatArrayOf(0f, 0f, 0f, 1f)
    @Volatile private var latestPoseTimestampNs = 0L
    @Volatile private var latestEuler = floatArrayOf(0f, 0f, 0f)
    @Volatile private var fx = 0f
    @Volatile private var fy = 0f
    @Volatile private var cx = 0f
    @Volatile private var cy = 0f
    @Volatile private var imgWidth = 0
    @Volatile private var imgHeight = 0
    @Volatile private var imgRotation = 0
    @Volatile private var planes: Array<Any> = arrayOf()
    @Volatile private var trackingState = TRACKING_UNAVAILABLE

    override fun getPluginName(): String = "AtlasARCore"

    override fun onMainActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        // Unused; ARCore install flow is handled synchronously in initializeAr().
    }

    override fun onMainRequestPermissionsResult(requestCode: Int, permissions: Array<String>?, grantResults: IntArray?) {
        if (requestCode == REQUEST_CAMERA_PERMISSION) {
            val granted = grantResults != null && grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            permissionGranted = granted
            Log.i(TAG, "Camera permission result: $granted")
        }
    }

    override fun onGodotMainLoopStarted() {
        // Worker thread is created lazily by initialize_ar().
    }

    @UsedByGodot
    fun shutdown() {
        stopCameraInternal()
        try {
            session?.close()
        } catch (_: Throwable) {
        }
        session = null
        workerThread?.quitSafely()
        workerThread = null
        workerHandler = null
    }

    // --- Public Godot API --------------------------------------------------------

    @UsedByGodot
    fun initialize_ar(): Int {
        val act: Activity = activity ?: return AR_UNSUPPORTED
        // 1. Camera permission (runtime permission, must be granted by the user).
        if (ContextCompat.checkSelfPermission(act, Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            permissionGranted = false
            act.runOnUiThread {
                ActivityCompat.requestPermissions(act, arrayOf(Manifest.permission.CAMERA), REQUEST_CAMERA_PERMISSION)
            }
            lastError = "camera_permission_pending"
            trackingState = TRACKING_UNAVAILABLE
            return AR_OK // Permission dialog is asynchronous. Tracking stays UNAVAILABLE until granted.
        }
        permissionGranted = true

        // 2. ARCore availability / installation (must run on the UI thread).
        var installOk = false
        act.runOnUiThread {
            try {
                when (ArCoreApk.getInstance().requestInstall(act, !installRequested)) {
                    ArCoreApk.InstallStatus.INSTALLED -> installOk = true
                    ArCoreApk.InstallStatus.INSTALL_REQUESTED -> {
                        installRequested = true
                        lastError = "arcore_install_requested"
                    }
                }
            } catch (e: Exception) {
                lastError = "arcore_install_error:${e.javaClass.simpleName}"
            }
        }
        if (!installOk) {
            return AR_PERMISSION_PENDING
        }

        // 3. Create or resume the ARCore session on the worker thread.
        ensureWorker()
        var result = AR_OK
        val latch = java.util.concurrent.CountDownLatch(1)
        workerHandler?.post {
            try {
                if (session == null) {
                    session = Session(act).apply {
                        val config = Config(this)
                        config.planeFindingMode = Config.PlaneFindingMode.HORIZONTAL_AND_VERTICAL
                        config.lightEstimationMode = Config.LightEstimationMode.AMBIENT_INTENSITY
                        config.focusMode = Config.FocusMode.AUTO
                        if (isDepthModeSupported(Config.DepthMode.AUTOMATIC)) {
                            config.depthMode = Config.DepthMode.AUTOMATIC
                        }
                        configure(config)
                    }
                }
                session?.resume()
                lastError = ""
            } catch (e: UnavailableArcoreNotInstalledException) {
                lastError = "arcore_not_installed"; result = AR_UNSUPPORTED
            } catch (e: UnavailableUserDeclinedInstallationException) {
                lastError = "arcore_install_declined"; result = AR_UNSUPPORTED
            } catch (e: UnavailableApkTooOldException) {
                lastError = "arcore_too_old"; result = AR_UNSUPPORTED
            } catch (e: UnavailableSdkTooOldException) {
                lastError = "arcore_sdk_too_old"; result = AR_UNSUPPORTED
            } catch (e: UnavailableDeviceNotCompatibleException) {
                lastError = "device_not_compatible"; result = AR_UNSUPPORTED
            } catch (e: CameraNotAvailableException) {
                lastError = "camera_not_available"; result = AR_CAMERA_FAILURE
            } catch (e: Throwable) {
                lastError = "arcore_init_error:${e.javaClass.simpleName}"; result = AR_UNKNOWN_ERROR
            }
            latch.countDown()
        }
        latch.await()
        return result
    }

    @UsedByGodot
    fun start_camera(): Boolean {
        if (session == null) return false
        if (!permissionGranted) return false
        // csak egy képkocka-hurok futhat
        if (cameraRunning.getAndSet(true)) return true
        ensureWorker()
        workerHandler?.post {
            try {
                session?.resume()
            } catch (e: Throwable) {
                lastError = "camera_resume_failed"
                cameraRunning.set(false)
            }
            scheduleFrame(0)
        }
        return true
    }

    @UsedByGodot
    fun stop_camera() {
        stopCameraInternal()
    }

    private fun stopCameraInternal() {
        cameraRunning.set(false)
        val handler = workerHandler
        if (handler != null) {
            val latch = java.util.concurrent.CountDownLatch(1)
            handler.post {
                try {
                    session?.pause()
                } catch (_: Throwable) {
                }
                latch.countDown()
            }
            latch.await()
        }
        trackingState = TRACKING_UNAVAILABLE
    }

    @UsedByGodot
    fun get_camera_frame(): Dictionary {
        val out = Dictionary()
        val bytes = latestRgba
        if (bytes.isEmpty() || latestWidth == 0) {
            out["available"] = false
            return out
        }
        out["available"] = true
        out["width"] = latestWidth
        out["height"] = latestHeight
        out["format"] = "rgba8"
        out["bytes"] = bytes
        out["timestamp_ns"] = latestFrameTimestampNs
        out["texture"] = null
        out["texture_id"] = -1
        return out
    }

    @UsedByGodot
    fun get_device_pose(): Dictionary {
        val out = Dictionary()
        out["valid"] = latestPoseValid
        out["position"] = latestPos
        out["rotation"] = latestRot // [x, y, z, w]
        out["timestamp_ns"] = latestPoseTimestampNs
        out["tracking_state"] = trackingState
        return out
    }

    @UsedByGodot
    fun get_tracking_state(): Int = trackingState

    @UsedByGodot
    fun get_detected_planes(): Array<Any> = planes

    @UsedByGodot
    fun get_camera_intrinsics(): Dictionary {
        val out = Dictionary()
        out["fx"] = fx
        out["fy"] = fy
        out["cx"] = cx
        out["cy"] = cy
        out["width"] = imgWidth
        out["height"] = imgHeight
        out["image_rotation"] = imgRotation
        return out
    }

    @UsedByGodot
    fun get_platform_info(): Dictionary {
        val out = Dictionary()
        out["backend"] = "arcore"
        out["real_ar"] = true
        out["os"] = "Android"
        out["device"] = "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}"
        out["sdk_int"] = android.os.Build.VERSION.SDK_INT
        out["camera_fps"] = latestFps
        out["last_error"] = lastError
        out["arcore_version"] = try { com.google.ar.core.ArCoreApk.getInstance().let { "arcore" } } catch (_: Throwable) { "unknown" }
        // Battery temperature is the closest public thermal signal on Android.
        out["temperature_c"] = readBatteryTemperature()
        out["error"] = lastError
        return out
    }

    @UsedByGodot
    fun get_capabilities(): Dictionary {
        val out = Dictionary()
        out["ar"] = true
        out["camera"] = true
        out["native_vision"] = true
        out["plane_detection"] = true
        out["depth"] = session?.isDepthModeSupported(Config.DepthMode.AUTOMATIC) == true
        out["camera_fps"] = latestFps
        return out
    }

    /** Sets the width of the RGBA passthrough/AI frame (height follows aspect). */
    @UsedByGodot
    fun set_frame_width(width: Int) {
        frameWidth = width.coerceIn(160, 640)
    }

    // --- Internals ---------------------------------------------------------------

    private fun ensureWorker() {
        if (workerThread == null) {
            workerThread = HandlerThread("AtlasARCore").also { it.start() }
            workerHandler = Handler(workerThread!!.looper)
        }
    }

    private fun scheduleFrame(delayMs: Long) {
        workerHandler?.postDelayed({ processNextFrame() }, delayMs)
    }

    private var cameraTexture = 0

    // Az ARCore update() GL-kontextust és kamera-textúrát követel a hívó szálon.
    private fun ensureGl(s: com.google.ar.core.Session) {
        if (cameraTexture == 0) {
            val egl = android.opengl.EGL14.eglGetDisplay(android.opengl.EGL14.EGL_DEFAULT_DISPLAY)
            val version = IntArray(2)
            android.opengl.EGL14.eglInitialize(egl, version, 0, version, 1)
            val attribs = intArrayOf(android.opengl.EGL14.EGL_RENDERABLE_TYPE, android.opengl.EGL14.EGL_OPENGL_ES2_BIT,
                android.opengl.EGL14.EGL_SURFACE_TYPE, android.opengl.EGL14.EGL_PBUFFER_BIT, android.opengl.EGL14.EGL_NONE)
            val configs = arrayOfNulls<android.opengl.EGLConfig>(1)
            android.opengl.EGL14.eglChooseConfig(egl, attribs, 0, configs, 0, 1, IntArray(1), 0)
            val context = android.opengl.EGL14.eglCreateContext(egl, configs[0], android.opengl.EGL14.EGL_NO_CONTEXT,
                intArrayOf(android.opengl.EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, android.opengl.EGL14.EGL_NONE), 0)
            val surface = android.opengl.EGL14.eglCreatePbufferSurface(egl, configs[0],
                intArrayOf(android.opengl.EGL14.EGL_WIDTH, 1, android.opengl.EGL14.EGL_HEIGHT, 1, android.opengl.EGL14.EGL_NONE), 0)
            check(android.opengl.EGL14.eglMakeCurrent(egl, surface, surface, context)) { "egl_failed" }
            cameraTexture = glTextureId()
        }
        s.setCameraTextureName(cameraTexture)
    }

    private fun processNextFrame() {
        if (!cameraRunning.get()) return
        val s = session ?: return
        var nextDelay = 16L
        try {
            ensureGl(s)
            val frame: Frame = s.update()
            handleFrame(frame)
        } catch (e: CameraNotAvailableException) {
            lastError = "camera_not_available"
            cameraRunning.set(false)
            return
        } catch (e: Throwable) {
            lastError = "frame_error:${e.javaClass.simpleName}"
            nextDelay = 100L
        }
        if (cameraRunning.get()) scheduleFrame(nextDelay)
    }

    private var frameCounter = 0
    private var fpsWindowStartNs = 0L

    private fun handleFrame(frame: Frame) {
        val camera: Camera = frame.camera
        val tState = camera.trackingState
        trackingState = when (tState) {
            TrackingState.TRACKING -> TRACKING_TRACKING
            TrackingState.PAUSED -> {
                val reason: TrackingFailureReason = camera.trackingFailureReason
                if (reason == TrackingFailureReason.INSUFFICIENT_LIGHT) lastError = "poor_lighting"
                TRACKING_LIMITED
            }
            else -> TRACKING_UNAVAILABLE
        }
        // Device pose. ARCore camera pose: +X right, +Y up, -Z forward (matches Godot).
        if (tState == TrackingState.TRACKING) {
            val pose: Pose = camera.pose
            val t = pose.translation
            val q = pose.rotationQuaternion
            latestPos = floatArrayOf(t[0], t[1], t[2])
            latestRot = floatArrayOf(q[0], q[1], q[2], q[3])
            latestPoseValid = true
            latestPoseTimestampNs = frame.timestamp
        } else {
            latestPoseValid = false
        }
        // Intrinsics
        val intr = camera.imageIntrinsics
        val focal = intr.focalLength
        val principal = intr.principalPoint
        val dims = intr.imageDimensions
        fx = focal[0]; fy = focal[1]; cx = principal[0]; cy = principal[1]
        imgWidth = dims[0]; imgHeight = dims[1]
        imgRotation = 0 // ARCore Java API does not expose the sensor rotation; display uses the activity rotation.

        // Planes
        planes = updatePlanes()

        // Camera image -> small RGBA buffer for passthrough display + AI.
        var image: Image? = null
        try {
            image = frame.acquireCameraImage()
            val srcW = image.width
            val srcH = image.height
            val outW = frameWidth
            val outH = ((outW.toDouble() * srcH / srcW).roundToInt() / 2) * 2
            val rgba = yuv420ToRgba(image, outW, outH)
            latestRgba = rgba
            latestWidth = outW
            latestHeight = outH
            latestFrameTimestampNs = frame.timestamp
            frameCounter++
            if (fpsWindowStartNs == 0L) fpsWindowStartNs = frame.timestamp
            val elapsed = frame.timestamp - fpsWindowStartNs
            if (elapsed >= 1_000_000_000L) {
                latestFps = frameCounter * 1e9 / elapsed
                frameCounter = 0
                fpsWindowStartNs = frame.timestamp
            }
        } catch (e: Throwable) {
            // Frame not ready yet, keep the previous buffer.
        } finally {
            image?.close()
        }
    }

    private fun updatePlanes(): Array<Any> {
        val out = ArrayList<Any>()
        val s = session ?: return out.toTypedArray()
        for (plane: Plane in s.getAllTrackables(Plane::class.java)) {
            if (plane.trackingState != TrackingState.TRACKING) continue
            val d = Dictionary()
            d["id"] = plane.hashCode().toString()
            val p = plane.centerPose.translation
            d["position"] = floatArrayOf(p[0], p[1], p[2])
            val q = plane.centerPose.rotationQuaternion
            d["rotation"] = floatArrayOf(q[0], q[1], q[2], q[3])
            d["size"] = floatArrayOf(plane.extentX, plane.extentZ)
            d["type"] = if (plane.type == Plane.Type.HORIZONTAL_UPWARD_FACING) "horizontal" else if (plane.type == Plane.Type.VERTICAL) "vertical" else "horizontal_down"
            out.add(d)
        }
        return out.toTypedArray()
    }

    private fun readBatteryTemperature(): Double {
        return try {
            val intent = activity?.registerReceiver(null, android.content.IntentFilter(android.content.Intent.ACTION_BATTERY_CHANGED))
            val tenths = intent?.getIntExtra(android.os.BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE) ?: Int.MIN_VALUE
            if (tenths == Int.MIN_VALUE) 0.0 else tenths / 10.0
        } catch (_: Throwable) {
            0.0
        }
    }

    /**
     * Converts a YUV_420_888 ARCore camera image to a downscaled RGBA byte array.
     * Nearest-neighbour sampling keeps this fast enough for 15-30 FPS on mobile.
     */
    private fun yuv420ToRgba(image: Image, outW: Int, outH: Int): ByteArray {
        val srcW = image.width
        val srcH = image.height
        val yPlane = image.planes[0]
        val uPlane = image.planes[1]
        val vPlane = image.planes[2]
        val yBuf: ByteBuffer = yPlane.buffer
        val uBuf: ByteBuffer = uPlane.buffer
        val vBuf: ByteBuffer = vPlane.buffer
        val yRowStride = yPlane.rowStride
        val yPixelStride = yPlane.pixelStride
        val uRowStride = uPlane.rowStride
        val uPixelStride = uPlane.pixelStride
        val vRowStride = vPlane.rowStride
        val vPixelStride = vPlane.pixelStride

        val out = ByteArray(outW * outH * 4)
        var o = 0
        for (oy in 0 until outH) {
            val sy = (oy.toLong() * srcH / outH).toInt().coerceIn(0, srcH - 1)
            val yRow = sy * yRowStride
            val uvRow = sy / 2
            for (ox in 0 until outW) {
                val sx = (ox.toLong() * srcW / outW).toInt().coerceIn(0, srcW - 1)
                val yVal = yBuf.get(yRow + sx * yPixelStride).toInt() and 0xFF
                val uvIndex = uvRow * uRowStride + (sx / 2) * uPixelStride
                val uVal = (uBuf.get(uvIndex).toInt() and 0xFF) - 128
                val vVal = (vBuf.get(uvRow * vRowStride + (sx / 2) * vPixelStride).toInt() and 0xFF) - 128
                // BT.601 full-range conversion
                val y = yVal
                val r = (y + 1.402f * vVal).toInt().coerceIn(0, 255)
                val g = (y - 0.344136f * uVal - 0.714136f * vVal).toInt().coerceIn(0, 255)
                val b = (y + 1.772f * uVal).toInt().coerceIn(0, 255)
                out[o++] = r.toByte()
                out[o++] = g.toByte()
                out[o++] = b.toByte()
                out[o++] = 255.toByte()
            }
        }
        return out
    }

    @Suppress("unused")
    private fun glTextureId(): Int {
        val ids = IntArray(1)
        GLES20.glGenTextures(1, ids, 0)
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, ids[0])
        return ids[0]
    }
}
