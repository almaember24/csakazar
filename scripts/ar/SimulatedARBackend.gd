class_name SimulatedARBackend
extends ARBackend
## Non-AR fallback backend. Used on desktop and on phones without AR support.
## It never claims to do camera passthrough or world tracking. Practice mode
## uses it as a plain 3D range, not as AR.

var _yaw: float = 0.0
var _pitch: float = 0.0
var _pose_valid: bool = false


func _init(reason: String = "desktop_practice") -> void:
	backend_name = "simulated_practice"
	is_real_ar = false
	last_error = reason


func initialize_ar() -> int:
	# This backend is a deliberate fallback: the AR layer reports "unavailable"
	# so that the UI shows the compatibility message and practice mode.
	return AtlasConstants.ARInitResult.UNSUPPORTED_DEVICE


func start_camera() -> bool:
	return false


func set_look_angles(yaw: float, pitch: float) -> void:
	_yaw = yaw
	_pitch = pitch
	_pose_valid = true


func get_tracking_state() -> int:
	return AtlasConstants.TrackingState.UNAVAILABLE


func get_device_pose() -> Dictionary:
	var basis := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	return {
		"valid": _pose_valid,
		"position": Vector3.ZERO,
		"rotation": basis.get_rotation_quaternion(),
		"timestamp_ns": Time.get_ticks_usec() * 1000,
	}


func get_platform_info() -> Dictionary:
	return {
		"backend": backend_name,
		"real_ar": false,
		"os": OS.get_name(),
		"device": OS.get_model_name(),
		"temperature_c": null,
		"reason": last_error,
	}


func get_capabilities() -> Dictionary:
	return {
		"ar": false,
		"camera": false,
		"native_vision": false,
		"practice_fallback": true,
	}
