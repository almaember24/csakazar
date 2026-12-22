# ATLAS AR — AI models

ATLAS AR runs person detection and 17-keypoint pose estimation **on the device**.
Frames are processed in memory only; nothing is stored or uploaded.

> **Model weights are not bundled in this repository.** They are large binaries
> with their own licenses. Run the export script below to generate them. Until
> you do, the native vision plugin reports `initialize_model() == false` and the
> game shows **no detections** (it never fabricates them). Practice mode and
> all UI still work; online AR targeting needs the model files.

## Expected files

| Platform | File | Format | Input | Size (approx.) |
|---|---|---|---|---|
| Android | `models/detection/atlas_yolo11n_pose_int8.tflite` | TensorFlow Lite, INT8 quantized | 1×640×640×3 RGB | ~3.2 MB |
| iOS | `models/detection/atlas_yolo11n_pose_int8.mlpackage` (or `.mlmodelc`) | Core ML (Neural Engine) | 640×640 RGB | ~3–5 MB |

Naming is defined in `models/manifest.json`.

## Base model and license

* Model: **YOLO11n-pose** (Ultralytics), 17 COCO keypoints (nose, eyes, ears,
  shoulders, elbows, wrists, hips, knees, ankles).
* License: **AGPL-3.0** (Ultralytics). If you distribute a build that includes
  the exported weights, you must comply with AGPL-3.0 or obtain an Ultralytics
  enterprise license. `tools/export_models.py --license-accept` enforces that you
  have read this.
* Only the *n-pose* model is used. No custom training data is shipped.

## Exporting

```bash
pip install "ultralytics>=8.3" tensorflow coremltools onnx
python tools/export_models.py --license-accept --all
```

What the script does:

1. Downloads `yolo11n-pose.pt` via Ultralytics.
2. Exports **TFLite INT8**: `yolo export model=yolo11n-pose.pt format=tflite int8=True imgsz=640 data=coco8-pose.yaml`
   and copies the result to `models/detection/atlas_yolo11n_pose_int8.tflite`.
3. Exports **Core ML** (on macOS or Linux with `coremltools`):
   `yolo export model=yolo11n-pose.pt format=coreml nms=True imgsz=640` and copies
   the `.mlpackage` to `models/detection/atlas_yolo11n_pose_int8.mlpackage`.
4. Writes `models/manifest.json` with SHA-256 hashes and sizes.

## Runtime contract

Android (`AtlasVision` plugin, `native/android/ai_plugin/.../AtlasVisionPlugin.kt`):

```
initialize_model(tflite_path, "") -> bool
process_frame(rgba_bytes, width, height) -> Array[Dictionary]
  [{ "bbox": [x, y, w, h] (normalized, origin top-left),
     "confidence": float,
     "class": "person",
     "keypoints": [[x, y, z, v] × 17] (normalized, origin top-left) }]
get_inference_time() -> ms
get_backend_name() -> "nnapi" | "gpu" | "xnnpack" | "unavailable"
```

iOS (`AtlasVision` plugin, `native/ios/ai_plugin/Sources/AtlasVision.swift`):
the same calls, with Core ML / Vision output in the same normalized format.

GDScript (`scripts/ai/VisionService.gd`) consumes this output, applies
smoothing, tracking IDs, occlusion handling and reacquisition
(`PersonTracker.gd`), classifies body coverage (full body, partial body, head,
arms, hands, legs, feet, upper body: `BodyPartModel.gd`) and enforces the
targeting policy (`TargetPolicy.gd`: only `ACTIVE_CONSENTED` registered players).

## Why no model file in the release ZIP

The Sandbox that produced this release has no GPU/PyTorch toolchain and must not
redistribute AGPL weights without attribution; the export script makes the step
reproducible in a few minutes on any workstation.
