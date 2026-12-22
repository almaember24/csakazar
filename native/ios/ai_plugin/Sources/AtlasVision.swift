import Foundation
import CoreML
import Vision
import Accelerate

/// ATLAS AR — on-device AI plugin for iOS (Godot iOS plugin, singleton "AtlasVision").
///
/// Runs a quantized person/pose detector on RGBA frames produced by the
/// AtlasARKit plugin. Acceleration: Core ML with the Neural Engine when the
/// model supports it, then GPU, then CPU (Core ML chooses automatically).
///
/// Models (Core ML, quantized, under models/):
///   - atlas_yolo11n_pose_int8.mlpackage / .mlmodelc   (person boxes + 17 keypoints)
///
/// Output per detection:
///   { bbox: [x, y, w, h] (normalized), confidence, keypoints: Array of 17 {x, y, z, v} }
///
/// Privacy: frames are processed in memory only. Nothing is stored or uploaded.
/// Only consenting registered match participants can become targets (GDScript).
@objc(AtlasVision)
public final class AtlasVision: NSObject {

    private var visionModel: VNCoreMLModel?
    private var request: VNCoreMLRequest?
    private var backendName = "cpu"
    private var lastInferenceMs: Double = 0
    private var modelInfo: [String: Any] = [:]
    private let queue = DispatchQueue(label: "com.atlasar.vision", qos: .userInitiated)
    private let ciContext = CIContext()

    // MARK: - Godot API

    @objc public func get_backend_name() -> String {
        return backendName
    }

    @objc public func initialize_model(_ modelPath: String, _ poseModelPath: String) -> Bool {
        let url = URL(fileURLWithPath: modelPath)
        let compiled: URL
        if url.pathExtension == "mlmodelc" {
            compiled = url
        } else {
            do {
                compiled = try MLModel.compileModel(at: url)
            } catch {
                NSLog("AtlasVision: cannot compile model at \(modelPath): \(error)")
                return false
            }
        }
        do {
            let config = MLModelConfiguration()
            config.computeUnits = .all // Neural Engine + GPU + CPU, best available
            let model = try MLModel(contentsOf: compiled, configuration: config)
            let vnModel = try VNCoreMLModel(for: model)
            self.visionModel = vnModel
            let req = VNCoreMLRequest(model: vnModel)
            req.imageCropAndScaleOption = .scaleFill
            self.request = req
            backendName = "coreml_all"
            var info: [String: Any] = [
                "input_size": 640,
                "backend": backendName,
                "compute_units": "all",
            ]
            info["model_path"] = modelPath
            modelInfo = info
            return true
        } catch {
            NSLog("AtlasVision: failed to load model: \(error)")
            return false
        }
    }

    @objc public func get_model_info() -> [String: Any] {
        return modelInfo
    }

    @objc public func get_inference_time() -> Double {
        return lastInferenceMs
    }

    /// Runs detection on one RGBA frame. Returns an array of detection dictionaries.
    /// Never returns fabricated data: on failure it returns an empty array.
    @objc public func process_frame(_ rgba: Data, width: Int, height: Int) -> [[String: Any]] {
        guard let request = request, width > 0, height > 0, rgba.count >= width * height * 4 else { return [] }
        let start = DispatchTime.now()
        var results: [[String: Any]] = []
        queue.sync {
            guard let pixelBuffer = makePixelBuffer(rgba: rgba, width: width, height: height) else { return }
            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
            do {
                try handler.perform([request])
                results = parse(observations: request.results ?? [])
            } catch {
                NSLog("AtlasVision: inference failed: \(error)")
            }
        }
        lastInferenceMs = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000.0
        return results
    }

    // MARK: - Frame preparation

    private func makePixelBuffer(rgba: Data, width: Int, height: Int) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &buffer)
        guard status == kCVReturnSuccess, let pb = buffer else { return nil }
        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }
        guard let base = CVPixelBufferGetBaseAddress(pb) else { return nil }
        let dst = base.assumingMemoryBound(to: UInt8.self)
        let dstStride = CVPixelBufferGetBytesPerRow(pb)
        rgba.withUnsafeBytes { raw in
            guard let src = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            for y in 0..<height {
                let s = y * width * 4
                let d = y * dstStride
                for x in 0..<width {
                    let si = s + x * 4
                    let di = d + x * 4
                    dst[di] = src[si + 2]      // B
                    dst[di + 1] = src[si + 1]  // G
                    dst[di + 2] = src[si]      // R
                    dst[di + 3] = 255
                }
            }
        }
        return pb
    }

    // MARK: - Output parsing

    /// Parses VNRecognizedPointsObservation / VNDetectedObjectObservation results.
    /// YOLO11n-pose exported to Core ML with an NMS + pose pipeline yields
    /// VNRecognizedPointsObservation objects with 17 recognized points (COCO order).
    private func parse(observations: [VNObservation]) -> [[String: Any]] {
        var out: [[String: Any]] = []
        for obs in observations {
            guard let pointsObs = obs as? VNRecognizedPointsObservation else { continue }
            let box = pointsObs.boundingBox // normalized, origin bottom-left
            let confidence = pointsObs.confidence
            if confidence < 0.35 { continue }
            let bbox: [Float] = [
                Float(box.origin.x),
                Float(1.0 - box.origin.y - box.size.height),
                Float(box.size.width),
                Float(box.size.height),
            ]
            let keypointNames: [VNRecognizedPointsObservation.KeypointName] = [
                .nose, .leftEye, .rightEye, .leftEar, .rightEar,
                .leftShoulder, .rightShoulder, .leftElbow, .rightElbow,
                .leftWrist, .rightWrist, .leftHip, .rightHip,
                .leftKnee, .rightKnee, .leftAnkle, .rightAnkle,
            ]
            var keypoints: [[String: Any]] = []
            let recognized = pointsObs.recognizedPoints
            for name in keypointNames {
                if let p = recognized[name] {
                    // Vision coordinates: origin bottom-left -> convert to top-left image space.
                    keypoints.append([
                        "x": Float(p.location.x),
                        "y": Float(1.0 - p.location.y),
                        "z": 0.0,
                        "v": Float(p.confidence),
                    ])
                } else {
                    keypoints.append(["x": 0.0, "y": 0.0, "z": 0.0, "v": 0.0])
                }
            }
            out.append([
                "bbox": bbox,
                "confidence": Float(confidence),
                "class": "person",
                "keypoints": keypoints,
            ])
        }
        return out
    }
}
