extends Node
## Performance governor. Autoload: PerfGovernor.
## Measures real frame times on the running device and scales quality:
## dynamic resolution, adaptive AI inference frequency and thermal-aware
## quality reduction. No numbers are invented here.

signal snapshot_updated(snapshot: Dictionary)

var fps: float = 0.0
var avg_frame_ms: float = 16.6
var max_frame_ms: float = 0.0
var cpu_frame_ms: float = 0.0
var ram_mb: float = 0.0
var static_mem_mb: float = 0.0
var render_scale: float = 1.0
var quality_level: int = 2
var thermal_state: int = 0  # 0 nominal, 1 fair, 2 serious, 3 critical (from native if available)
var temperature_c: Variant = null
var sample_count: int = 0

var _frame_counter: int = 0
var _second_accum: float = 0.0
var _ms_accum: float = 0.0
var _ms_window: int = 0
var _governor_timer: float = 0.0
var _overheat_frames: int = 0
var _sample_timer: float = 0.0
var _snapshot: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SettingsStore.settings_changed.connect(apply_quality_settings)
	apply_quality_settings()


func apply_quality_settings() -> void:
	quality_level = int(SettingsStore.get_value("quality"))
	var base := SettingsStore.quality_scale()
	if bool(SettingsStore.get_value("dynamic_resolution")):
		render_scale = clampf(minf(render_scale, base), 0.5, base)
	else:
		render_scale = base
	_apply_render_scale()
	VisionService.set_target_fps(float(SettingsStore.get_value("inference_fps")))


func _apply_render_scale() -> void:
	var vp := get_viewport()
	if vp != null:
		var current := vp.scaling_3d_scale
		if not is_equal_approx(current, render_scale):
			vp.scaling_3d_scale = render_scale


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_frame_counter += 1
	_second_accum += delta
	_ms_accum += delta * 1000.0
	_ms_window += 1
	max_frame_ms = maxf(max_frame_ms, delta * 1000.0)

	if _second_accum >= 1.0:
		fps = float(_frame_counter) / _second_accum
		_frame_counter = 0
		_second_accum = 0.0

	if _ms_window >= 30:
		avg_frame_ms = _ms_accum / float(_ms_window)
		_ms_accum = 0.0
		_ms_window = 0
		sample_count += 1
		cpu_frame_ms = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		static_mem_mb = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
		ram_mb = static_mem_mb
		var info := PlatformAR.get_platform_info()
		temperature_c = info.get("temperature_c", null)

	_governor_timer += delta
	if _governor_timer >= 0.5:
		_governor_timer = 0.0
		_run_governor()


func _run_governor() -> void:
	var base := SettingsStore.quality_scale()
	var dynamic := bool(SettingsStore.get_value("dynamic_resolution"))
	# Thermal / load based scaling.
	if avg_frame_ms > 24.0 or fps > 0.0 and fps < 42.0:
		_overheat_frames += 1
		if dynamic:
			render_scale = maxf(0.5, render_scale - 0.05)
	elif avg_frame_ms < 14.0 and fps >= 55.0:
		_overheat_frames = maxi(0, _overheat_frames - 1)
		if dynamic:
			render_scale = minf(base, render_scale + 0.025)
	# Sustained load: reduce AI inference frequency and extra shadow quality.
	if temperature_c != null:
		var t := float(temperature_c)
		if t >= 45.0:
			thermal_state = 3
		elif t >= 42.0:
			thermal_state = 2
		elif t >= 39.0:
			thermal_state = 1
		else:
			thermal_state = 0
	elif _overheat_frames > 10:
		thermal_state = mini(3, 1 + int(_overheat_frames / 10) - 1)
	else:
		thermal_state = 0
	VisionService.adapt_to_frame_time(avg_frame_ms)
	if thermal_state >= 2:
		VisionService.set_target_fps(minf(VisionService.target_inference_fps, 12.0))
	if thermal_state >= 3:
		VisionService.set_target_fps(minf(VisionService.target_inference_fps, 8.0))
		if dynamic:
			render_scale = maxf(0.5, render_scale - 0.05)
	_apply_render_scale()


func get_snapshot() -> Dictionary:
	var frame_ms := 1000.0 / fps if fps > 0.0 else avg_frame_ms
	return {
		"fps": fps,
		"frame_ms": frame_ms,
		"avg_frame_ms": avg_frame_ms,
		"max_frame_ms": max_frame_ms,
		"cpu_frame_ms": cpu_frame_ms,
		"ram_mb": ram_mb,
		"static_mem_mb": static_mem_mb,
		"render_scale": render_scale,
		"quality_level": quality_level,
		"quality_name": SettingsStore.quality_name(),
		"thermal_state": thermal_state,
		"temperature_c": temperature_c,
		"ai_inference_ms": VisionService.last_inference_ms,
		"ai_avg_inference_ms": VisionService.avg_inference_ms,
		"ai_fps": VisionService.inference_fps,
		"ai_target_fps": VisionService.target_inference_fps,
		"detections": VisionService.last_tracked.size(),
		"active_targets": VisionService.tracker.active_target_count(),
		"tracking_state": PlatformAR.tracking_state_name(),
		"latency_ms": Net.latency_ms,
		"samples": sample_count,
	}


func reset() -> void:
	fps = 0.0
	avg_frame_ms = 16.6
	max_frame_ms = 0.0
	ram_mb = 0.0
	cpu_frame_ms = 0.0
	render_scale = SettingsStore.quality_scale()
	_overheat_frames = 0
	thermal_state = 0
	sample_count = 0
