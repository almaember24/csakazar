extends Node
## VisionService abstraction. Autoload: VisionService.
## Public API (same on Android and iOS):
##   initialize_model(), process_frame(), get_detections(), get_pose_keypoints(),
##   get_tracking_ids(), get_inference_time()
## Native side: Android "AtlasVision" (TFLite/ONNX Runtime) or iOS "AtlasVision"
## (Core ML / Vision). Without the native plugin the service reports
## unavailable and returns NO detections. It never invents people.
## Privacy: frames stay on the device. Nothing is uploaded or stored.

signal model_ready(success: bool)
signal targets_changed(tracks: Array)

const VISION_SINGLETON := "AtlasVision"
const MODEL_PATH := "res://models/detection/atlas_yolo11n_pose_int8.tflite"
const POSE_MODEL_PATH := "res://models/pose/atlas_pose_int8.tflite"

enum Backend { NATIVE, UNAVAILABLE }

var backend: int = Backend.UNAVAILABLE
var backend_name: String = "unavailable"
var model_initialized: bool = false
var model_loaded_path: String = ""
var tracker: PersonTracker = PersonTracker.new()

# Inference timing (measured on device, never fabricated).
var last_inference_ms: float = 0.0
var avg_inference_ms: float = 0.0
var inference_fps: float = 0.0
var inference_count: int = 0
var target_inference_fps: float = 20.0
var _infer_accum: float = 0.0
var _infer_fps_window: float = 0.0
var _infer_frames_window: int = 0
var last_detections: Array = []
var last_tracked: Array = []
var _native: Object = null
var _native_fail_count: int = 0
var _model_info: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Engine.has_singleton(VISION_SINGLETON):
		_native = Engine.get_singleton(VISION_SINGLETON)
		backend = Backend.NATIVE
		backend_name = str(_native.call("get_backend_name")) if _native.has_method("get_backend_name") else "native"
	else:
		backend = Backend.UNAVAILABLE
		backend_name = "unavailable"


func is_available() -> bool:
	return backend == Backend.NATIVE and _native != null


func initialize_model(path: String = "") -> bool:
	if not is_available():
		model_initialized = false
		model_ready.emit(false)
		return false
	var use_path := path if path != "" else MODEL_PATH
	if not FileAccess.file_exists(use_path) and not use_path.begins_with("res://"):
		model_initialized = false
		model_ready.emit(false)
		return false
	var ok := false
	if _native.has_method("initialize_model"):
		ok = bool(_native.call("initialize_model", _as_file(use_path), _as_file(POSE_MODEL_PATH)))
	model_initialized = ok
	model_loaded_path = use_path if ok else ""
	if ok and _native.has_method("get_model_info"):
		var info: Variant = _native.call("get_model_info")
		if typeof(info) == TYPE_DICTIONARY:
			_model_info = info
	model_ready.emit(ok)
	return ok


func _process(delta: float) -> void:
	if backend != Backend.NATIVE or _native == null:
		return
	_infer_fps_window += delta
	if _infer_fps_window >= 1.0:
		inference_fps = float(_infer_frames_window) / _infer_fps_window
		_infer_frames_window = 0
		_infer_fps_window = 0.0


func process_frame(frame: Dictionary = {}) -> Array:
	## Runs detection on a camera frame (or lets the native side use its own
	## latest frame), then updates the tracker. Returns tracked detections.
	if not is_available() or not model_initialized:
		last_detections = []
		return get_detections()
	var min_interval := 1.0 / maxf(1.0, target_inference_fps)
	_infer_accum += get_process_delta_time()
	if _infer_accum < min_interval:
		return get_detections()
	_infer_accum = 0.0
	var start_usec := Time.get_ticks_usec()
	var raw: Variant = null
	if _native.has_method("process_frame"):
		# Native inference works on the RGBA frame bytes produced by the AR plugin
		# (Android: AtlasARCore, iOS: AtlasARKit). Frames stay on the device.
		var bytes: Variant = frame.get("bytes", null)
		var width := int(frame.get("width", 0))
		var height := int(frame.get("height", 0))
		if typeof(bytes) == TYPE_PACKED_BYTE_ARRAY and width > 0 and height > 0:
			raw = _native.call("process_frame", bytes, width, height)
	elif _native.has_method("get_detections"):
		raw = _native.call("get_detections")
	var elapsed_ms := float(Time.get_ticks_usec() - start_usec) / 1000.0
	if typeof(raw) == TYPE_ARRAY:
		last_detections = raw
		_native_fail_count = 0
	elif typeof(raw) == TYPE_DICTIONARY and raw.has("detections"):
		last_detections = raw["detections"]
		if raw.has("inference_time_ms"):
			elapsed_ms = float(raw["inference_time_ms"])
	else:
		_native_fail_count += 1
		if _native_fail_count > 30:
			# Native inference keeps failing: report unavailable instead of stale data.
			last_detections = []
	last_inference_ms = elapsed_ms
	avg_inference_ms = elapsed_ms if inference_count == 0 else avg_inference_ms * 0.9 + elapsed_ms * 0.1
	inference_count += 1
	_infer_frames_window += 1
	var tracked := tracker.update(last_detections, get_process_delta_time())
	last_tracked = tracked
	targets_changed.emit(tracked)
	return tracked


func get_detections() -> Array:
	return last_tracked


func get_pose_keypoints(track_id: int) -> Array:
	var t: Variant = tracker.get_track(track_id)
	if typeof(t) == TYPE_DICTIONARY:
		return t.get("keypoints", [])
	return []


func get_tracking_ids() -> Array:
	return tracker.get_tracking_ids()


func get_inference_time() -> float:
	return last_inference_ms


func get_active_targets() -> Array:
	return tracker.get_active_targets()


func bind_participant(player_id: String, player_name: String, team: int, consented: bool, active: bool = true) -> int:
	var id := tracker.bind_nearest_to_player(player_id, player_name, team, consented, active)
	return id


func bind_track(track_id: int, player_id: String, player_name: String, team: int, consented: bool, active: bool = true) -> bool:
	return tracker.bind_participant(track_id, player_id, consented, active, player_name, team)


func participant_left(player_id: String) -> void:
	tracker.participant_left(player_id)


func set_target_fps(fps: float) -> void:
	target_inference_fps = clampf(fps, 5.0, 30.0)


func adapt_to_frame_time(avg_frame_ms: float) -> void:
	## Thermal / load aware inference frequency. Keeps AI between 8 and 30 FPS.
	if avg_frame_ms > 28.0:
		set_target_fps(maxf(8.0, target_inference_fps - 2.0))
	elif avg_frame_ms < 14.0:
		set_target_fps(minf(30.0, target_inference_fps + 1.0))


func get_model_info() -> Dictionary:
	return {
		"available": is_available(),
		"backend": backend_name,
		"initialized": model_initialized,
		"model_path": ENGINE_MODEL_LABEL,
		"inference_ms": last_inference_ms,
		"avg_inference_ms": avg_inference_ms,
		"inference_fps": inference_fps,
		"target_fps": target_inference_fps,
		"detections": last_tracked.size(),
		"active_targets": tracker.active_target_count(),
		"info": _model_info,
	}


const ENGINE_MODEL_LABEL := "yolo11n-pose int8 (person detection + 17 keypoints)"


func reset() -> void:
	tracker.reset()
	last_detections = []
	last_tracked = []
	last_inference_ms = 0.0
	avg_inference_ms = 0.0
	inference_count = 0
	_infer_accum = 0.0


## Native code cannot open res:// files inside an exported package, so copy
## the model to user:// and hand over a real filesystem path.
func _as_file(path: String) -> String:
	if not path.begins_with("res://") or not FileAccess.file_exists(path):
		return ProjectSettings.globalize_path(path)
	var target := "user://" + path.get_file()
	var data := FileAccess.get_file_as_bytes(path)
	var out := FileAccess.open(target, FileAccess.WRITE)
	if out != null:
		out.store_buffer(data)
		out.close()
	return ProjectSettings.globalize_path(target)
