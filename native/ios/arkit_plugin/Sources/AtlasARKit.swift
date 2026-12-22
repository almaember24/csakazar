import Foundation
import ARKit
import CoreImage
import UIKit

/// ATLAS AR — ARKit native AR backend for iOS (Godot iOS plugin, singleton "AtlasARKit").
///
/// Exposes the PlatformAR interface to GDScript:
///   initialize_ar(), start_camera(), stop_camera(), get_camera_frame(),
///   get_device_pose(), get_tracking_state(), get_detected_planes(),
///   get_camera_intrinsics(), get_platform_info(), get_capabilities()
///
/// The ARSession runs with ARWorldTrackingConfiguration (world tracking, plane
/// detection, light estimation). Camera frames are converted to small RGBA byte
/// buffers (320 px wide) for passthrough display and for the AtlasVision plugin.
/// Frames stay on the device: nothing is stored or uploaded.
///
/// Registration: the exported `atlas_arkit_init` C symbol in atlas_arkit_init.mm
/// creates this object and registers it as the "AtlasARKit" engine singleton.
@objc(AtlasARKit)
public final class AtlasARKit: NSObject, ARSessionDelegate {

    // Values mirror AtlasConstants.TrackingState / AtlasConstants.ARInitResult in GDScript.
    private let trackingUnavailable = 0
    private let trackingLimited = 1
    private let trackingTracking = 2
    private let arOk = 0
    private let arUnsupported = 1
    private let arPermissionDenied = 2
    private let arCameraFailure = 3
    private let arUnknownError = 4

    private var session: ARSession?
    private var cameraRunning = false
    private var lastError = ""
    private var frameWidth: Int = 320
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    private let lock = NSLock()
    private var latestRgba: Data = Data()
    private var latestWidth = 0
    private var latestHeight = 0
    private var latestTimestamp: Int64 = 0
    private var latestFps: Double = 0
    private var frameCounter = 0
    private var fpsWindowStart: TimeInterval = 0
    private var poseValid = false
    private var posePosition: [Float] = [0, 0, 0]
    private var poseRotation: [Float] = [0, 0, 0, 1]
    private var poseTimestamp: Int64 = 0
    private var trackingStateValue = 0
    private var planes: [[String: Any]] = []
    private var intrinsics: [String: Any] = ["fx": 0.0, "fy": 0.0, "cx": 0.0, "cy": 0.0, "width": 0, "height": 0, "image_rotation": 0]

    public override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(onThermalChange), name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
    }

    // MARK: - Godot API

    @objc public func initialize_ar() -> Int {
        guard ARWorldTrackingConfiguration.isSupported else {
            lastError = "arkit_unsupported"
            return arUnsupported
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return createSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self = self else { return }
                if granted { _ = self.createSession() } else { self.lastError = "camera_permission_denied" }
            }
            lastError = "camera_permission_pending"
            return arOk
        default:
            lastError = "camera_permission_denied"
            return arPermissionDenied
        }
    }

    private func createSession() -> Int {
        if session == nil {
            let s = ARSession()
            s.delegate = self
            session = s
        }
        return arOk
    }

    @objc public func start_camera() -> Bool {
        if session == nil {
            let r = createSession()
            if r != arOk { return false }
        }
        guard let s = session else { return false }
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        config.environmentTexturing = .automatic
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            config.frameSemantics.insert(.personSegmentationWithDepth)
        }
        s.run(config, options: [.resetTracking, .removeExistingAnchors])
        cameraRunning = true
        lastError = ""
        return true
    }

    @objc public func stop_camera() {
        cameraRunning = false
        session?.pause()
        lock.lock()
        trackingStateValue = trackingUnavailable
        poseValid = false
        lock.unlock()
    }

    @objc public func set_frame_width(_ width: Int) {
        frameWidth = max(160, min(640, width))
    }

    @objc public func get_camera_frame() -> [String: Any] {
        lock.lock()
        let data = latestRgba
        let w = latestWidth
        let h = latestHeight
        let ts = latestTimestamp
        lock.unlock()
        if data.isEmpty || w == 0 { return ["available": false] }
        return [
            "available": true,
            "width": w,
            "height": h,
            "format": "rgba8",
            "bytes": data,
            "timestamp_ns": ts,
            "texture": NSNull(),
            "texture_id": -1,
        ]
    }

    @objc public func get_device_pose() -> [String: Any] {
        lock.lock()
        defer { lock.unlock() }
        return [
            "valid": poseValid,
            "position": posePosition,   // [x, y, z]
            "rotation": poseRotation,   // [x, y, z, w]
            "timestamp_ns": poseTimestamp,
            "tracking_state": trackingStateValue,
        ]
    }

    @objc public func get_tracking_state() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return trackingStateValue
    }

    @objc public func get_detected_planes() -> [[String: Any]] {
        lock.lock()
        defer { lock.unlock() }
        return planes
    }

    @objc public func get_camera_intrinsics() -> [String: Any] {
        lock.lock()
        defer { lock.unlock() }
        return intrinsics
    }

    @objc public func get_platform_info() -> [String: Any] {
        lock.lock()
        let fps = latestFps
        let err = lastError
        lock.unlock()
        let device = UIDevice.current
        return [
            "backend": "arkit",
            "real_ar": true,
            "os": "iOS",
            "device": device.model,
            "system_version": device.systemVersion,
            "camera_fps": fps,
            "last_error": err,
            "thermal_state": thermalStateIndex(ProcessInfo.processInfo.thermalState),
            "temperature_c": NSNull(),
        ]
    }

    @objc public func get_capabilities() -> [String: Any] {
        return [
            "ar": true,
            "camera": true,
            "native_vision": true,
            "plane_detection": true,
            "depth": ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth),
            "person_segmentation": ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth),
        ]
    }

    private func thermalStateIndex(_ state: ProcessInfo.ThermalState) -> Int {
        switch state {
        case .nominal: return 0
        case .fair: return 1
        case .serious: return 2
        case .critical: return 3
        @unknown default: return 0
        }
    }

    @objc private func onThermalChange() {
        // Thermal state is read on demand in get_platform_info().
    }

    // MARK: - ARSessionDelegate

    public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard cameraRunning else { return }
        let camera = frame.camera
        let state: Int
        switch camera.trackingState {
        case .normal: state = trackingTracking
        case .limited(let reason):
            state = trackingLimited
            if reason == .insufficientFeatures { lastError = "insufficient_features" }
            if reason == .relocalizing { lastError = "relocalizing" }
        default: state = trackingUnavailable
        }
        lock.lock()
        trackingStateValue = state
        if state == trackingTracking {
            let t = camera.transform.columns.3
            posePosition = [Float(t.x), Float(t.y), Float(t.z)]
            let q = simd_quatf(camera.transform)
            poseRotation = [q.imag.x, q.imag.y, q.imag.z, q.real]
            poseValid = true
            poseTimestamp = Int64(frame.timestamp * 1_000_000_000)
        } else {
            poseValid = false
        }
        let imgRes = camera.imageResolution
        let intr = camera.intrinsics
        intrinsics = [
            "fx": Double(intr[0][0] * Double(frameWidth) / Double(imgRes.width)),
            "fy": Double(intr[1][1] * Double(frameWidth) / Double(imgRes.width)),
            "cx": Double(intr[0][2] * Double(frameWidth) / Double(imgRes.width)),
            "cy": Double(intr[1][2] * Double(frameWidth) / Double(imgRes.width)),
            "width": frameWidth,
            "height": Int(Double(frameWidth) * Double(imgRes.height) / Double(imgRes.width)),
            "image_rotation": 90, // portrait capture, landscape-left interface
        ]
        // Planes from anchors.
        var newPlanes: [[String: Any]] = []
        for anchor in frame.anchors {
            if let plane = anchor as? ARPlaneAnchor, plane.alignment == .horizontal || plane.alignment == .vertical {
                let t = plane.transform.columns.3
                newPlanes.append([
                    "id": plane.identifier.uuidString,
                    "position": [Float(t.x), Float(t.y), Float(t.z)],
                    "size": [plane.planeExtent.width, plane.planeExtent.height],
                    "type": plane.alignment == .horizontal ? "horizontal" : "vertical",
                ])
            }
        }
        planes = newPlanes
        lock.unlock()

        // Camera frame -> small RGBA buffer (passthrough display + AI input).
        if let rgba = convertFrame(frame.capturedImage) {
            lock.lock()
            latestRgba = rgba.data
            latestWidth = rgba.width
            latestHeight = rgba.height
            latestTimestamp = Int64(frame.timestamp * 1_000_000_000)
            frameCounter += 1
            if fpsWindowStart == 0 { fpsWindowStart = frame.timestamp }
            let elapsed = frame.timestamp - fpsWindowStart
            if elapsed >= 1.0 {
                latestFps = Double(frameCounter) / elapsed
                frameCounter = 0
                fpsWindowStart = frame.timestamp
            }
            lock.unlock()
        }
    }

    public func session(_ session: ARSession, didFailWithError error: Error) {
        lastError = "arsession_error:\(error.localizedDescription)"
    }

    public func sessionWasInterrupted(_ session: ARSession) {
        lock.lock()
        trackingStateValue = trackingLimited
        lock.unlock()
    }

    public func sessionInterruptionEnded(_ session: ARSession) {
        lastError = ""
    }

    /// Converts a BGRA CVPixelBuffer to RGB A8 bytes scaled to `frameWidth`.
    private func convertFrame(_ pixelBuffer: CVPixelBuffer) -> (data: Data, width: Int, height: Int)? {
        let srcW = CVPixelBufferGetWidth(pixelBuffer)
        let srcH = CVPixelBufferGetHeight(pixelBuffer)
        let outW = frameWidth
        let outH = max(2, (frameWidth * srcH / max(1, srcW)) & ~1)
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let ptr = base.assumingMemoryBound(to: UInt8.self)
        var out = Data(count: outW * outH * 4)
        out.withUnsafeMutableBytes { raw in
            guard let dst = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            var o = 0
            for oy in 0..<outH {
                let sy = min(srcH - 1, oy * srcH / outH)
                let row = sy * bytesPerRow
                for ox in 0..<outW {
                    let sx = min(srcW - 1, ox * srcW / outW)
                    let p = row + sx * 4
                    dst[o] = ptr[p + 2]      // R (source is BGRA)
                    dst[o + 1] = ptr[p + 1]  // G
                    dst[o + 2] = ptr[p]      // B
                    dst[o + 3] = 255
                    o += 4
                }
            }
        }
        return (out, outW, outH)
    }
}
