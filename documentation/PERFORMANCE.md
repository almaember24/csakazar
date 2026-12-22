# ATLAS AR — Performance

**No on-device benchmark has been run.** The build environment has no Android device, no iOS
device and no GPU. Everything below describes the mechanisms implemented in the code and how to
measure them; it does not claim measured numbers.

## 1. Design targets (not measured)

| Metric | Target | How it is pursued |
|---|---|---|
| Render frame time | ≤ 16.7 ms (60 fps) on mid-range phones, ≥ 30 fps under thermal pressure | Forward Mobile renderer, low-poly procedural meshes, no realtime GI, minimal lights |
| AR camera → display latency | ≤ 2 frames | Native camera frame scaled to 320 px wide RGBA, one texture upload per frame |
| AI inference | 15–30 fps on Android (NNAPI/GPU), 20–60 fps on iOS (Neural Engine) | Input 640×640 INT8; inference throttled separately from rendering |
| Network | ≤ 20 position updates/s/client, shot results server-acknowledged | Position send throttling in `NetworkClient`, server tick 10 Hz |

## 2. Implemented mechanisms

### Object pooling
* `scripts/effects/EffectPool.gd` — preallocates pooled effect nodes (laser beams, hit flashes, markers) and reuses them; no per-shot `instantiate()` in combat.
* `WeaponModels.gd` — per-weapon meshes are built once and reused.
* UI list rows for leaderboards/profiles are rebuilt only on data change.

### Dynamic resolution
* `PerfGovernor.gd` watches the smoothed frame time and computes a quality level (0 = high, 1 = medium, 2 = low). It scales the 3D viewport resolution scale (1.0 → 0.85 → 0.7 → 0.55) using `get_viewport().scaling_3d_scale` and notifies listeners (`quality_changed`).

### Thermal-aware scaling
* Thermal state comes from the platform plugin (`get_platform_info()["thermal_state"]`: 0 nominal, 1 fair, 2 serious, 3 critical; Android `PowerManager.getCurrentThermalStatus()`, iOS `ProcessInfo.thermalState`).
* State 1 (fair): AI inference target FPS 15 → 10, effects density capped.
* State 2 (serious): AI 10 → 5 fps, render scale ≤ 0.7, effect pool emit rate halved.
* State 3 (critical): AI 5 → 2 fps, render scale ≤ 0.55, lowest effects, HUD update rate reduced.
* The governor recovers gradually when frame time and thermal state improve (hysteresis to avoid oscillation).

### AI pipeline cost control
* Frames processed at a capped rate independent of render rate; only the newest frame is used.
* `VisionService` drops frames when inference is slower than the frame period.
* Model input is 640×640 INT8 (~3.2 MB TFLite) — the smallest YOLO11 pose variant.
* Tracking (`PersonTracker`) runs on the small number of detections (typically ≤ 8), not on pixels.

### Effects and materials
* One custom shader (`assets/materials/grid_floor.gdshader`), procedural geometry, no large textures.
* Audio is 23 small mono WAV files (760 KB total).

## 3. How to measure on a device

```bash
# Android frame timing & thermal
adb shell dumpsys gfxinfo com.atlasar.game framestats
adb shell dumpsys thermalservice | grep -i "Thermal Status"
adb logcat -s godot:V AtlasARCore:V AtlasVision:V
```

In game: **Settings → Performance overlay** (`scripts/ui/PerfOverlay.gd`) shows FPS, frame time,
render scale, AI inference ms, AI fps, tracking state, thermal state, camera fps.

For iOS use Xcode Instruments (Time Profiler, Metal System Trace) and `os_signpost` around
`AtlasARKit.session(_:didUpdate:)` and `AtlasVision.process_frame`.

## 4. Known cost risks (unmeasured)

* Uploading a 320 px RGBA texture per camera frame (~320×240×4 = 300 KB) over JNI/ObjC bridge each frame; expected to be acceptable but not measured. Lower `frame_width` if needed.
* TFLite GPU delegate startup adds latency on first inference; the plugin falls back to NNAPI/XNNPACK.
* The ARCore plugin converts YUV_420_888 → RGBA on a background executor thread, not on the render thread.
