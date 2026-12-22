class_name ARBackend
extends RefCounted
## Abstract AR backend. Android (ARCore) and iOS (ARKit) backends implement the
## same interface. Gameplay code only talks to the PlatformAR autoload.

var backend_name: String = "base"
var is_real_ar: bool = false
var last_error: String = ""


func initialize_ar() -> int:
	return AtlasConstants.ARInitResult.UNSUPPORTED_DEVICE


func start_camera() -> bool:
	return false


func stop_camera() -> void:
	pass


func poll() -> void:
	pass


func get_camera_frame() -> Dictionary:
	return {
		"available": false,
		"width": 0,
		"height": 0,
		"timestamp_ns": 0,
		"texture": null,
		"texture_id": -1,
	}


func get_device_pose() -> Dictionary:
	return {
		"valid": false,
		"position": Vector3.ZERO,
		"rotation": Quaternion.IDENTITY,
		"timestamp_ns": 0,
	}


func get_tracking_state() -> int:
	return AtlasConstants.TrackingState.UNAVAILABLE


func get_detected_planes() -> Array:
	return []


func get_camera_intrinsics() -> Dictionary:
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
	return {
		"backend": backend_name,
		"real_ar": is_real_ar,
		"os": OS.get_name(),
		"device": OS.get_model_name(),
		"temperature_c": null,
	}


func get_capabilities() -> Dictionary:
	return {
		"ar": is_real_ar,
		"camera": is_real_ar,
		"native_vision": false,
	}
