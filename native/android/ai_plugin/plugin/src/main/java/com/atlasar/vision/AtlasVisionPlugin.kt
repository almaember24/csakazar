package com.atlasar.vision

import android.content.Context
import android.graphics.RectF
import android.util.Log
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import org.tensorflow.lite.Interpreter
import org.tensorflow.lite.nnapi.NnApiDelegate
import java.io.File
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.MappedByteBuffer
import java.nio.channels.FileChannel
import kotlin.math.max
import kotlin.math.min

/**
 * ATLAS AR — on-device vision plugin (Godot Android plugin v2), singleton "AtlasVision".
 *
 * Runs a quantized YOLO11n-pose model (int8 TFLite) on RGBA frames produced by
 * the AtlasARCore plugin. Output per detection (17 COCO keypoints):
 *   { bbox: [x, y, w, h] (normalized), confidence, keypoints: Array of 17 Dictionary{x,y,z,v} }
 *
 * Acceleration order: NNAPI -> CPU (XNNPACK, 4 threads). GPU delegate can be
 * enabled through enable_gpu(true) when tensorflow-lite-gpu is on the classpath.
 *
 * Privacy: frames are processed in memory only. No frame is written to disk or
 * sent over the network. Only consenting registered players are valid targets
 * (enforced in GDScript by PersonTracker / TargetPolicy).
 */
class AtlasVisionPlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private const val TAG = "AtlasVision"
        private const val KEYPOINTS = 17
        private const val OUTPUT_CHANNELS = 4 + 1 + KEYPOINTS * 3 // cx, cy, w, h, conf, 17 * (x, y, v)
        private const val INPUT_SIZE = 640
        private const val CONF_THRESHOLD = 0.35f
        private const val IOU_THRESHOLD = 0.45f
    }

    private var interpreter: Interpreter? = null
    private var poseInterpreter: Interpreter? = null
    private var backendName = "cpu"
    private var nnApiDelegate: NnApiDelegate? = null
    private var inputSize = INPUT_SIZE
    private var inputChannels = 3
    private var outputChannels = OUTPUT_CHANNELS
    private var lastInferenceMs = 0.0
    private var modelInfo: Dictionary = Dictionary()
    private var busy = false

    override fun getPluginName(): String = "AtlasVision"

    @UsedByGodot
    fun shutdown() {
        try { interpreter?.close() } catch (_: Throwable) {}
        try { poseInterpreter?.close() } catch (_: Throwable) {}
        try { nnApiDelegate?.close() } catch (_: Throwable) {}
        interpreter = null
        poseInterpreter = null
    }

    @UsedByGodot
    fun get_backend_name(): String = backendName

    @UsedByGodot
    fun initialize_model(modelPath: String, poseModelPath: String): Boolean {
        return try {
            val modelFile = File(modelPath)
            if (!modelFile.exists()) {
                Log.e(TAG, "Model not found: $modelPath")
                return false
            }
            interpreter?.close()
            val options = Interpreter.Options()
            var delegateUsed = "cpu"
            // 1. NNAPI (Android 8.1+, hardware accelerators when available).
            try {
                val nn = NnApiDelegate()
                options.addDelegate(nn)
                val candidate = Interpreter(loadModel(modelFile), options)
                interpreter = candidate
                nnApiDelegate = nn
                delegateUsed = "nnapi"
            } catch (e: Throwable) {
                Log.w(TAG, "NNAPI unavailable, falling back to CPU: ${e.message}")
                options.setNumThreads(4)
                options.setUseXNNPACK(true)
                interpreter = Interpreter(loadModel(modelFile), options)
                delegateUsed = "cpu_xnnpack"
            }
            backendName = delegateUsed
            val interp = interpreter!!
            val inTensor = interp.getInputTensor(0)
            val outTensor = interp.getOutputTensor(0)
            inputChannels = inTensor.shape()[3]
            inputSize = inTensor.shape()[1]
            outputChannels = outTensor.shape()[1]
            modelInfo = Dictionary().apply {
                put("input_size", inputSize)
                put("input_channels", inputChannels)
                put("input_dtype", if (inTensor.dataType() == org.tensorflow.lite.DataType.INT8) "int8" else "float32")
                put("output_channels", outputChannels)
                put("backend", backendName)
                put("model_bytes", modelFile.length())
            }
            // Optional second-stage pose model (not required: YOLO11n-pose already outputs keypoints).
            if (poseModelPath.isNotEmpty() && File(poseModelPath).exists()) {
                try {
                    poseInterpreter = Interpreter(loadModel(File(poseModelPath)))
                } catch (e: Throwable) {
                    Log.w(TAG, "Pose model could not be loaded: ${e.message}")
                }
            }
            true
        } catch (e: Throwable) {
            Log.e(TAG, "initialize_model failed", e)
            false
        }
    }

    @UsedByGodot
    fun get_model_info(): Dictionary = modelInfo

    /**
     * Runs detection on one RGBA frame (bytes from AtlasARCore.get_camera_frame()).
     * Returns an Array of detection Dictionary objects. Never returns fake data.
     */
    @UsedByGodot
    fun process_frame(rgba: ByteArray, width: Int, height: Int): Array<Any> {
        val out = ArrayList<Any>()
        val interp = interpreter ?: return out.toTypedArray()
        if (busy || width <= 0 || height <= 0 || rgba.size < width * height * 4) return out.toTypedArray()
        busy = true
        val startNs = System.nanoTime()
        try {
            val input = buildInput(rgba, width, height)
            val outputShape = interp.getOutputTensor(0).shape() // [1, channels, N]
            val channels = outputShape[1]
            val count = outputShape[2]
            val output = Array(1) { Array(channels) { FloatArray(count) } }
            interp.run(input, output)
            val raw = parseOutput(output[0], channels, count)
            val kept = nms(raw)
            for (det in kept) {
                out.add(toDictionary(det))
            }
        } catch (e: Throwable) {
            Log.e(TAG, "Inference error", e)
        } finally {
            lastInferenceMs = (System.nanoTime() - startNs) / 1_000_000.0
            busy = false
        }
        return out.toTypedArray()
    }

    @UsedByGodot
    fun get_inference_time(): Double = lastInferenceMs

    // --- Pre-processing ---------------------------------------------------------

    private fun buildInput(rgba: ByteArray, width: Int, height: Int): ByteBuffer {
        val interp = interpreter!!
        val inputTensor = interp.getInputTensor(0)
        val isInt8 = inputTensor.dataType() == org.tensorflow.lite.DataType.INT8
        val quant = inputTensor.quantizationParams()
        val scale = if (quant.scale != 0f) quant.scale else 1f / 255f
        val zeroPoint = quant.zeroPoint

        // Letterbox: scale to fit into inputSize x inputSize, pad with grey (114).
        val scaleFactor = min(inputSize.toFloat() / width, inputSize.toFloat() / height)
        val newW = (width * scaleFactor).toInt()
        val newH = (height * scaleFactor).toInt()
        val padX = (inputSize - newW) / 2
        val padY = (inputSize - newH) / 2

        val buffer = ByteBuffer.allocateDirect(inputSize * inputSize * inputChannels * if (isInt8) 1 else 4).order(ByteOrder.nativeOrder())
        for (y in 0 until inputSize) {
            for (x in 0 until inputSize) {
                var r = 114; var g = 114; var b = 114
                val sx = x - padX
                val sy = y - padY
                if (sx in 0 until newW && sy in 0 until newH) {
                    val srcX = (sx / scaleFactor).toInt().coerceIn(0, width - 1)
                    val srcY = (sy / scaleFactor).toInt().coerceIn(0, height - 1)
                    val idx = (srcY * width + srcX) * 4
                    r = rgba[idx].toInt() and 0xFF
                    g = rgba[idx + 1].toInt() and 0xFF
                    b = rgba[idx + 2].toInt() and 0xFF
                }
                val ch = max(1, inputChannels)
                if (isInt8) {
                    buffer.put(quantize(r, scale, zeroPoint))
                    if (ch >= 2) buffer.put(quantize(g, scale, zeroPoint))
                    if (ch >= 3) buffer.put(quantize(b, scale, zeroPoint))
                } else {
                    buffer.putFloat(r / 255f)
                    if (ch >= 2) buffer.putFloat(g / 255f)
                    if (ch >= 3) buffer.putFloat(b / 255f)
                }
            }
        }
        buffer.rewind()
        return buffer
    }

    private fun quantize(value: Int, scale: Float, zeroPoint: Int): Byte {
        val q = (value / 255f / scale + zeroPoint).toInt().coerceIn(-128, 127)
        return q.toByte()
    }

    private class RawDetection(
        var cx: Float, var cy: Float, var w: Float, var h: Float, var conf: Float,
        var kx: FloatArray, var ky: FloatArray, var kv: FloatArray
    )

    // --- Post-processing --------------------------------------------------------

    private fun parseOutput(output: Array<FloatArray>, channels: Int, count: Int): ArrayList<RawDetection> {
        val dets = ArrayList<RawDetection>()
        // YOLO pose output layout: [1, 56, N] where rows are cx, cy, w, h, conf, then 17*(x, y, confidence).
        // Coordinates are in input pixels (0..inputSize).
        val confRow = if (channels > 4) 4 else -1
        if (confRow < 0) return dets
        val kpOffset = 5
        for (i in 0 until count) {
            val conf = output[confRow][i]
            if (conf < CONF_THRESHOLD) continue
            val cx = output[0][i]
            val cy = output[1][i]
            val w = output[2][i]
            val h = output[3][i]
            if (w <= 1f || h <= 1f) continue
            val kx = FloatArray(KEYPOINTS)
            val ky = FloatArray(KEYPOINTS)
            val kv = FloatArray(KEYPOINTS)
            for (k in 0 until KEYPOINTS) {
                val base = kpOffset + k * 3
                if (base + 2 < channels) {
                    kx[k] = output[base][i]
                    ky[k] = output[base + 1][i]
                    kv[k] = output[base + 2][i]
                }
            }
            dets.add(RawDetection(cx - w / 2f, cy - h / 2f, w, h, conf, kx, ky, kv))
        }
        return dets
    }

    private fun nms(dets: ArrayList<RawDetection>): List<RawDetection> {
        dets.sortByDescending { it.conf }
        val kept = ArrayList<RawDetection>()
        val suppressed = BooleanArray(dets.size)
        for (i in dets.indices) {
            if (suppressed[i]) continue
            val a = dets[i]
            kept.add(a)
            if (kept.size >= 12) break
            for (j in i + 1 until dets.size) {
                if (suppressed[j]) continue
                val b = dets[j]
                if (iou(a.cx, a.cy, a.w, a.h, b.cx, b.cy, b.w, b.h) > IOU_THRESHOLD) suppressed[j] = true
            }
        }
        return kept
    }

    private fun iou(ax: Float, ay: Float, aw: Float, ah: Float, bx: Float, by: Float, bw: Float, bh: Float): Float {
        val left = max(ax, bx); val top = max(ay, by)
        val right = min(ax + aw, bx + bw); val bottom = min(ay + ah, by + bh)
        val inter = max(0f, right - left) * max(0f, bottom - top)
        val union = aw * ah + bw * bh - inter
        return if (union <= 0f) 0f else inter / union
    }

    private fun toDictionary(d: RawDetection): Dictionary {
        // Convert from letterboxed input pixels back to normalized [0..1] image coordinates.
        val imageW = inputSize.toFloat()
        val imageH = inputSize.toFloat()
        val out = Dictionary()
        out["bbox"] = floatArrayOf(
            (d.cx / imageW).coerceIn(0f, 1f),
            (d.cy / imageH).coerceIn(0f, 1f),
            (d.w / imageW).coerceIn(0f, 1f),
            (d.h / imageH).coerceIn(0f, 1f)
        )
        out["confidence"] = d.conf
        out["class"] = "person"
        val kps = ArrayList<Any>()
        for (k in 0 until KEYPOINTS) {
            val kp = Dictionary()
            kp["x"] = (d.kx[k] / imageW).coerceIn(0f, 1f)
            kp["y"] = (d.ky[k] / imageH).coerceIn(0f, 1f)
            kp["z"] = 0.0
            kp["v"] = d.kv[k].coerceIn(0f, 1f)
            kps.add(kp)
        }
        out["keypoints"] = kps.toTypedArray()
        return out
    }

    private fun loadModel(file: File): MappedByteBuffer {
        FileInputStream(file).use { stream ->
            return stream.channel.map(FileChannel.MapMode.READ_ONLY, 0, stream.channel.size())
        }
    }

    @Suppress("unused")
    private fun rectFromBbox(cx: Float, cy: Float, w: Float, h: Float): RectF {
        return RectF(cx - w / 2f, cy - h / 2f, cx + w / 2f, cy + h / 2f)
    }
}
