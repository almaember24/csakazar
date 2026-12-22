# Detection model directory

Place exported model files here:

* Android: `atlas_yolo11n_pose_int8.tflite`
* iOS: `atlas_yolo11n_pose_int8.mlpackage/`

Run `python tools/export_models.py --license-accept --all` from the Godot project
root. See `models/README.md` for details, license and runtime contract.

The files are intentionally not committed (`*.tflite`, `*.mlpackage`, `*.mlmodel*`
are listed in `.gitignore`). Files placed here are packed into the Godot export
as `res://models/detection/...`, which is the path `VisionService` passes to the
native plugin.
