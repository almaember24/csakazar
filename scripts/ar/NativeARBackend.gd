class_name NativeARBackend
extends ARBackend
## Bridge to the native Godot plugin singleton.
## Android exposes "AtlasARCore" (Kotlin + ARCore).
## iOS exposes "AtlasARKit" (Swift + ARKit).
## Both singletons expose the same PlatformAR method names, so the GDScript
## layer does not need to know which platform it is on.

var _plugin: Object = null
var _cached_pose: Dictionary = {}
var _cached_frame: Dictionary = {}
var _cached_tracking: int = AtlasConstants.TrackingState.UNAVAILABLE


func _init(singleton_name: String, plugin: Object) -> void:
	_plugin = plugin
	backend_name = singleton_name
	is_real_ar = true


func initialize_ar() -> int:
	if _plugin == null:
		last_error = "plugin_missing"
		return AtlasConstants.ARInitResult.UNSUPPORTED_DEVICE
	if _plugin.has_method("initialize_ar"):
		var res: Variant = _plugin.call("initialize_ar")
		if typeof(res) == TYPE_INT or typeof(res) == TYPE_FLOAT:
			var code: int = int(res)
			if code != AtlasConstants.ARInitResult.OK:
				last_error = "native_init_%d" % code
			return code
	return AtlasConstants.ARInitResult.OK


func start_camera() -> bool:
	if _plugin != null and _plugin.has_method("start_camera"):
		var res: Variant = _plugin.call("start_camera")
		if typeof(res) == TYPE_BOOL:
			if not res:
				last_error = "camera_start_failed"
			return res
		return true
	return false


func stop_camera() -> void:
	if _plugin != null and _plugin.has_method("stop_camera"):
		_plugin.call("stop_camera")


func poll() -> void:
	if _plugin == null:
		return
	if _plugin.has_method("get_device_pose"):
		var pose: Variant = _plugin.call("get_device_pose")
		if typeof(pose) == TYPE_DICTIONARY:
			_cached_pose = _normalize_pose(pose)
	if _plugin.has_method("get_tracking_state"):
		_cached_tracking = int(_plugin.call("get_tracking_state"))


static func _to_vec3(value: Variant) -> Vector3:
	if typeof(value) == TYPE_VECTOR3:
		return value
	if typeof(value) == TYPE_ARRAY and value.size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO


static func _to_quat(value: Variant) -> Quaternion:
	if typeof(value) == TYPE_QUATERNION:
		return value
	if typeof(value) == TYPE_ARRAY and value.size() >= 4:
		return Quaternion(float(value[0]), float(value[1]), float(value[2]), float(value[3]))
	if typeof(value) == TYPE_ARRAY and value.size() == 3:
		# Euler angles fallback [pitch, yaw, roll] in radians.
		return Quaternion.from_euler(Vector3(float(value[0]), float(value[1]), float(value[2])))
	return Quaternion.IDENTITY


static func _normalize_pose(pose: Dictionary) -> Dictionary:
	# Native plugins return plain float arrays ([x, y, z] / [x, y, z, w]) so there
	# is no dependency on engine vector types across the JNI / ObjC bridge.
	var out: Dictionary = pose.duplicate()
	out["position"] = _to_vec3(pose.get("position", [0.0, 0.0, 0.0]))
	out["rotation"] = _to_quat(pose.get("rotation", [0.0, 0.0, 0.0, 1.0]))
	out["valid"] = bool(pose.get("valid", false))
	return out


func get_camera_frame() -> Dictionary:
	if _plugin != null and _plugin.has_method("get_camera_frame"):
		var frame: Variant = _plugin.call("get_camera_frame")
		if typeof(frame) == TYPE_DICTIONARY:
			_cached_frame = frame
	return _cached_frame


func get_device_pose() -> Dictionary:
	if _cached_pose.is_empty():
		poll()
	return _cached_pose


func get_tracking_state() -> int:
	if _cached_pose.is_empty() and int(_cached_tracking) == AtlasConstants.TrackingState.UNAVAILABLE:
		poll()
	return _cached_tracking


func get_detected_planes() -> Array:
	if _plugin != null and _plugin.has_method("get_detected_planes"):
		var planes: Variant = _plugin.call("get_detected_planes")
		if typeof(planes) == TYPE_ARRAY:
			var out: Array = []
			for plane in planes:
				if typeof(plane) != TYPE_DICTIONARY:
					continue
				var p: Dictionary = plane.duplicate()
				p["position"] = _to_vec3(plane.get("position", [0.0, 0.0, 0.0]))
				p["rotation"] = _to_quat(plane.get("rotation", [0.0, 0.0, 0.0, 1.0]))
				var size_v: Variant = plane.get("size", [0.0, 0.0])
				if typeof(size_v) == TYPE_ARRAY and size_v.size() >= 2:
					p["size"] = Vector2(float(size_v[0]), float(size_v[1]))
				out.append(p)
			return out
	return []


func get_camera_intrinsics() -> Dictionary:
	if _plugin != null and _plugin.has_method("get_camera_intrinsics"):
		var intr: Variant = _plugin.call("get_camera_intrinsics")
		if typeof(intr) == TYPE_DICTIONARY:
			return intr
	return {
		"fx": 0.0,
		"fy": 0.0,
		"cx": 0.0,
		"cy": 0.0,
		"width": 0,
		"height": 0,
		"image_rotation": 0,
	}


func get_platform_info() -> Dictionary:
	var info: Dictionary = {
		"backend": backend_name,
		"real_ar": true,
		"os": OS.get_name(),
		"device": OS.get_model_name(),
		"temperature_c": null,
	}
	if _plugin != null and _plugin.has_method("get_platform_info"):
		var native_info: Variant = _plugin.call("get_platform_info")
		if typeof(native_info) == TYPE_DICTIONARY:
			for key in native_info.keys():
				info[key] = native_info[key]
	return info


func get_capabilities() -> Dictionary:
	var caps: Dictionary = {
		"ar": true,
		"camera": true,
		"native_vision": false,
		"plane_detection": true,
		"depth": false,
	}
	if _plugin != null and _plugin.has_method("get_capabilities"):
		var native_caps: Variant = _plugin.call("get_capabilities")
		if typeof(native_caps) == TYPE_DICTIONARY:
			for key in native_caps.keys():
				caps[key] = native_caps[key]
	return caps
