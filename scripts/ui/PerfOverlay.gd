class_name PerfOverlay
extends PanelContainer
## Performance monitor overlay. Shows measured values only:
## FPS, AI inference time, detection count, RAM, CPU frame time, network
## latency, quality level, AR tracking status, device temperature.

var _label: Label
var _timer: float = 0.0
var visible_overlay: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UIStyle.stylebox(Color(0, 0, 0, 0.62), Color(1, 1, 1, 0.12), 4, 1, 8))
	_label = UIStyle.label("", 11, Color(0.85, 0.95, 0.85), HORIZONTAL_ALIGNMENT_LEFT)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	refresh()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= 0.25:
		_timer = 0.0
		if visible_overlay:
			refresh()


func refresh() -> void:
	if _label == null:
		return
	var s := PerfGovernor.get_snapshot()
	var temp_text := "n/a"
	if s["temperature_c"] != null:
		temp_text = "%.1f C" % float(s["temperature_c"])
	var latency_text := "%d ms" % int(s["latency_ms"]) if int(s["latency_ms"]) >= 0 else "n/a"
	_label.text = "FPS %4.0f  %.1f ms\nAI  %.1f ms  %.0f fps  det %d  tgt %d\nRAM %.0f MB  CPU %.1f ms\nNET %s  Q %s  RES %.2f\nAR %s  THERM %d  TEMP %s" % [
		float(s["fps"]), float(s["frame_ms"]),
		float(s["ai_inference_ms"]), float(s["ai_fps"]), int(s["detections"]), int(s["active_targets"]),
		float(s["ram_mb"]), float(s["cpu_frame_ms"]),
		latency_text, str(s["quality_name"]), float(s["render_scale"]),
		str(s["tracking_state"]), int(s["thermal_state"]), temp_text,
	]
