extends Node
## PlatformAR abstraction layer. Autoload: PlatformAR.
## Public API (same for Android and iOS):
##   initialize_ar(), start_camera(), stop_camera(), get_camera_frame(),
##   get_device_pose(), get_tracking_state(), get_detected_planes(),
##   get_camera_intrinsics(), get_platform_info()
## Gameplay code must not call Android or iOS APIs directly.

signal ar_initialized(result: int)
signal tracking_state_changed(state: int)
signal camera_frame(frame: Dictionary)
signal ar_error(code: String)

const ANDROID_SINGLETON := "AtlasARCore"
const IOS_SINGLETON := "AtlasARKit"

var backend: ARBackend = null
var initialized: bool = false
var init_result: int = AtlasConstants.ARInitResult.UNKNOWN_ERROR
var camera_running: bool = false
var last_frame: Dictionary = {}
var _last_tracking_state: int = AtlasConstants.TrackingState.UNAVAILABLE
var _frames_this_second: int = 0
var camera_fps: float = 0.0
var _frame_texture: ImageTexture = null
var _fps_timer: float = 0.0
var _frame_counter: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_backend()


func _setup_backend() -> void:
	var os_name := OS.get_name()
	if os_name == "Android" and Engine.has_singleton(ANDROID_SINGLETON):
		backend = NativeARBackend.new(ANDROID_SINGLETON, Engine.get_singleton(ANDROID_SINGLETON))
	elif os_name == "iOS" and Engine.has_singleton(IOS_SINGLETON):
		backend = NativeARBackend.new(IOS_SINGLETON, Engine.get_singleton(IOS_SINGLETON))
	elif os_name == "Android" or os_name == "iOS":
		backend = SimulatedARBackend.new("native_plugin_missing")
	else:
		backend = SimulatedARBackend.new("desktop_practice")


func _process(delta: float) -> void:
	if backend == null:
		return
	backend.poll()
	_fps_timer += delta
	if _fps_timer >= 1.0:
		camera_fps = float(_frame_counter) / _fps_timer
		_frame_counter = 0
		_fps_timer = 0.0
	if not initialized:
		return
	var ts := backend.get_tracking_state()
	if ts != _last_tracking_state:
		_last_tracking_state = ts
		tracking_state_changed.emit(ts)
	if camera_running:
		var frame := backend.get_camera_frame()
		if bool(frame.get("available", false)):
			var tex_frame := _with_texture(frame)
			if str(tex_frame.get("timestamp_ns", "")) != str(last_frame.get("timestamp_ns", "")) or tex_frame.get("texture", null) != last_frame.get("texture", null):
				last_frame = tex_frame
				_frame_counter += 1
				camera_frame.emit(tex_frame)


func initialize_ar() -> int:
	if backend == null:
		_setup_backend()
	var result := backend.initialize_ar()
	initialized = true
	init_result = result
	if result == AtlasConstants.ARInitResult.PERMISSION_DENIED:
		last_frame = {}
		ar_error.emit("camera_permission_denied")
	elif result == AtlasConstants.ARInitResult.CAMERA_FAILURE:
		ar_error.emit("camera_failure")
	elif result == AtlasConstants.ARInitResult.UNSUPPORTED_DEVICE:
		ar_error.emit("ar_unsupported")
	ar_initialized.emit(result)
	return result


func start_camera() -> bool:
	if backend == null:
		return false
	if not initialized:
		initialize_ar()
	camera_running = backend.start_camera()
	if not camera_running:
		ar_error.emit("camera_start_failed")
	return camera_running


func stop_camera() -> void:
	if backend != null:
		backend.stop_camera()
	camera_running = false
	last_frame = {}


func _with_texture(frame: Dictionary) -> Dictionary:
	## Native plugins return raw RGBA bytes. Build (or refresh) a Godot texture
	## that the AR session uses as the camera passthrough background.
	if frame.get("texture", null) != null:
		return frame
	var bytes: Variant = frame.get("bytes", null)
	var width := int(frame.get("width", 0))
	var height := int(frame.get("height", 0))
	if typeof(bytes) != TYPE_PACKED_BYTE_ARRAY or width <= 0 or height <= 0:
		return frame
	var data: PackedByteArray = bytes
	if data.size() < width * height * 4:
		return frame
	var image := Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, data)
	if _frame_texture == null or _frame_texture.get_width() != width or _frame_texture.get_height() != height:
		_frame_texture = ImageTexture.create_from_image(image)
	else:
		_frame_texture.update(image)
	var out: Dictionary = frame.duplicate()
	out["texture"] = _frame_texture
	out.erase("bytes")  # Do not keep a second copy of the frame in memory.
	return out


func get_camera_frame() -> Dictionary:
	if backend == null:
		return {"available": false}
	var frame := backend.get_camera_frame()
	if bool(frame.get("available", false)):
		frame = _with_texture(frame)
		last_frame = frame
	return frame


func get_device_pose() -> Dictionary:
	if backend == null:
		return {"valid": false, "position": Vector3.ZERO, "rotation": Quaternion.IDENTITY}
	return backend.get_device_pose()


func get_tracking_state() -> int:
	if backend == null:
		return AtlasConstants.TrackingState.UNAVAILABLE
	return backend.get_tracking_state()


func tracking_state_name(state: int = -1) -> String:
	var s := state if state >= 0 else get_tracking_state()
	match s:
		AtlasConstants.TrackingState.TRACKING:
			return "TRACKING"
		AtlasConstants.TrackingState.LIMITED:
			return "LIMITED"
		_:
			return "UNAVAILABLE"


func get_detected_planes() -> Array:
	if backend == null:
		return []
	return backend.get_detected_planes()


func get_camera_intrinsics() -> Dictionary:
	if backend == null:
		return {"fx": 0.0, "fy": 0.0, "cx": 0.0, "cy": 0.0, "width": 0, "height": 0, "image_rotation": 0}
	return backend.get_camera_intrinsics()


func get_platform_info() -> Dictionary:
	var info: Dictionary = {
		"backend": "none",
		"real_ar": false,
		"os": OS.get_name(),
		"device": OS.get_model_name(),
		"temperature_c": null,
	}
	if backend != null:
		info = backend.get_platform_info()
	info["godot_version"] = Engine.get_version_info().get("string", "")
	info["game_version"] = AtlasConstants.GAME_VERSION
	return info


func get_capabilities() -> Dictionary:
	if backend == null:
		return {"ar": false, "camera": false, "native_vision": false}
	return backend.get_capabilities()


func is_real_ar() -> bool:
	return backend != null and backend.is_real_ar


func is_ar_available() -> bool:
	return is_real_ar() and init_result == AtlasConstants.ARInitResult.OK


func is_tracking() -> bool:
	return get_tracking_state() == AtlasConstants.TrackingState.TRACKING


func backend_name() -> String:
	return backend.backend_name if backend != null else "none"


func reset_for_tests(new_backend: ARBackend = null) -> void:
	if new_backend != null:
		backend = new_backend
	initialized = false
	init_result = AtlasConstants.ARInitResult.UNKNOWN_ERROR
	camera_running = false
	last_frame = {}
	_frame_texture = null
	_last_tracking_state = AtlasConstants.TrackingState.UNAVAILABLE
