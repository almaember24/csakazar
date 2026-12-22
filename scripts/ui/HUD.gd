class_name HUD
extends Control
## Gameplay HUD. Built for landscape gameplay with safe-area support.
## Elements: crosshair, hit marker, health, shield, weapon + ammo, scores,
## timer, target indicators for registered players, kill feed, status line,
## fire / reload / pause buttons and the performance monitor.

signal fire_pressed
signal reload_pressed
signal pause_pressed

var _draw_layer: Control
var _score_red: Label
var _score_blue: Label
var _timer_label: Label
var _mode_label: Label
var _status_label: Label
var _target_lock_label: Label
var _health_bar: ProgressBar
var _shield_bar: ProgressBar
var _health_text: Label
var _weapon_name: Label
var _weapon_style: Label
var _ammo_label: Label
var _reload_label: Label
var _feed_box: VBoxContainer
var _message_label: Label
var _fire_button: Button
var _reload_button: Button
var _pause_button: Button
var _perf: PanelContainer

var crosshair_color: Color = UIStyle.WHITE
var weapon_color: Color = UIStyle.RED
var hitmarker_time: float = 0.0
var hitmarker_kill: bool = false
var damage_flash: float = 0.0
var indicators: Array = []  # [{pos: Vector2 (viewport px), label: String, color: Color, health: float, target: bool}]
var safe_insets: Dictionary = {"left": 0, "top": 0, "right": 0, "bottom": 0}
var fire_button_enabled: bool = true
var _reload_remaining: float = 0.0
var _reload_total: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_layout_mobile()
	_update_safe_area()
	get_viewport().size_changed.connect(_update_safe_area)


func _update_safe_area() -> void:
	# Safe area: keeps UI away from notches, Dynamic Island and display cutouts.
	var screen_size := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	safe_insets = {"left": 0, "top": 0, "right": 0, "bottom": 0}
	if screen_size.x > 0 and screen_size.y > 0 and safe.size.x > 0 and safe.size.y > 0:
		var vp_size := get_viewport_rect().size
		var sx := vp_size.x / float(screen_size.x)
		var sy := vp_size.y / float(screen_size.y)
		safe_insets = {
			"left": maxf(0.0, float(safe.position.x) * sx),
			"top": maxf(0.0, float(safe.position.y) * sy),
			"right": maxf(0.0, float(screen_size.x - safe.end.x) * sx),
			"bottom": maxf(0.0, float(screen_size.y - safe.end.y) * sy),
		}
	if _root_margin != null:
		_root_margin.add_theme_constant_override("margin_left", int(safe_insets["left"]) + 10)
		_root_margin.add_theme_constant_override("margin_top", int(safe_insets["top"]) + 8)
		_root_margin.add_theme_constant_override("margin_right", int(safe_insets["right"]) + 10)
		_root_margin.add_theme_constant_override("margin_bottom", int(safe_insets["bottom"]) + 8)


var _root_margin: MarginContainer


func _build() -> void:
	# Draw layer (crosshair, indicators, flash) sits below the widgets.
	_draw_layer = Control.new()
	_draw_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_layer.draw.connect(_draw_overlay)
	add_child(_draw_layer)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_margin)

	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 0)
	_root_margin.add_child(layout)

	# ---- Top row
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 12)
	layout.add_child(top_row)

	_mode_label = UIStyle.label("PRACTICE", 14, UIStyle.MUTED)
	_mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_row.add_child(_mode_label)

	var score_box := HBoxContainer.new()
	score_box.add_theme_constant_override("separation", 10)
	score_box.alignment = BoxContainer.ALIGNMENT_CENTER
	score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(score_box)
	var red_chip := UIStyle.panel(Color(UIStyle.RED.r, UIStyle.RED.g, UIStyle.RED.b, 0.45), 8)
	red_chip.add_child(_make_score_label(true))
	score_box.add_child(red_chip)
	_timer_label = UIStyle.label("PRACTICE", 22, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_timer_label.custom_minimum_size = Vector2(110, 0)
	_timer_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	score_box.add_child(_timer_label)
	var blue_chip := UIStyle.panel(Color(UIStyle.BLUE.r, UIStyle.BLUE.g, UIStyle.BLUE.b, 0.45), 8)
	blue_chip.add_child(_make_score_label(false))
	score_box.add_child(blue_chip)

	var right_top := VBoxContainer.new()
	right_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_top.add_theme_constant_override("separation", 6)
	top_row.add_child(right_top)
	_status_label = UIStyle.label("AR: --", 13, UIStyle.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	right_top.add_child(_status_label)
	_target_lock_label = UIStyle.label("VIRTUAL TARGET  /  SCANNING", 11, UIStyle.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	right_top.add_child(_target_lock_label)
	_pause_button = UIStyle.small_button("II", UIStyle.WHITE)
	_pause_button.custom_minimum_size = Vector2(52, 44)
	_pause_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_pause_button.pressed.connect(func(): pause_pressed.emit())
	right_top.add_child(_pause_button)

	# "tap to aim" full-screen invisible touch area in the middle.
	var middle := Control.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(middle)
	_message_label = UIStyle.label("", 26, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_message_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(_message_label)

	# Kill feed (right side, above bottom row).
	_feed_box = VBoxContainer.new()
	_feed_box.alignment = BoxContainer.ALIGNMENT_END
	_feed_box.add_theme_constant_override("separation", 4)
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_feed_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_feed_box.offset_right = -16
	_feed_box.offset_bottom = -170
	_feed_box.offset_left = -420
	_feed_box.offset_top = -300
	add_child(_feed_box)

	# ---- Bottom row
	var bottom_row := HBoxContainer.new()
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_theme_constant_override("separation", 12)
	layout.add_child(bottom_row)

	# Vitals
	var vitals := VBoxContainer.new()
	vitals.custom_minimum_size = Vector2(240, 0)
	vitals.size_flags_vertical = Control.SIZE_SHRINK_END
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.add_theme_constant_override("separation", 4)
	bottom_row.add_child(vitals)
	var hp_row := HBoxContainer.new()
	hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.add_child(hp_row)
	hp_row.add_child(UIStyle.label("HP", 13, UIStyle.MUTED))
	_health_bar = UIStyle.progress_bar(UIStyle.WHITE, 14)
	_health_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_health_bar.max_value = 100
	_health_bar.value = 100
	hp_row.add_child(_health_bar)
	_health_text = UIStyle.label("100", 14, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	_health_text.custom_minimum_size = Vector2(40, 0)
	hp_row.add_child(_health_text)
	var sh_row := HBoxContainer.new()
	sh_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.add_child(sh_row)
	sh_row.add_child(UIStyle.label("SH", 13, UIStyle.MUTED))
	_shield_bar = UIStyle.progress_bar(UIStyle.BLUE, 10)
	_shield_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shield_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_shield_bar.max_value = 50
	_shield_bar.value = 50
	sh_row.add_child(_shield_bar)

	var flex := Control.new()
	flex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(flex)

	# Touch controls: reload + fire
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 12)
	controls.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom_row.add_child(controls)
	_reload_button = _touch_button("RELOAD", UIStyle.AMBER, Vector2(92, 92))
	_reload_button.pressed.connect(func(): reload_pressed.emit())
	controls.add_child(_reload_button)
	_fire_button = _touch_button("FIRE", weapon_color, Vector2(118, 118))
	_fire_button.pressed.connect(func(): fire_pressed.emit())
	controls.add_child(_fire_button)

	# Weapon card
	var weapon_card := VBoxContainer.new()
	weapon_card.custom_minimum_size = Vector2(190, 0)
	weapon_card.size_flags_vertical = Control.SIZE_SHRINK_END
	weapon_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_card.alignment = BoxContainer.ALIGNMENT_END
	weapon_card.add_theme_constant_override("separation", 0)
	bottom_row.add_child(weapon_card)
	_weapon_style = UIStyle.label("RIFLE", 13, UIStyle.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	weapon_card.add_child(_weapon_style)
	_ammo_label = UIStyle.label("30 / 30", 34, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	weapon_card.add_child(_ammo_label)
	_weapon_name = UIStyle.label("STANDARD LASER RIFLE", 11, UIStyle.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	weapon_card.add_child(_weapon_name)
	_reload_label = UIStyle.label("", 13, UIStyle.AMBER, HORIZONTAL_ALIGNMENT_RIGHT)
	weapon_card.add_child(_reload_label)

	# Performance overlay (top-left under mode label).
	_perf = PerfOverlay.new()
	_perf.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_perf.position = Vector2(10, 34)
	_perf.visible_overlay = bool(SettingsStore.get_value("show_perf_overlay"))
	_perf.visible = _perf.visible_overlay
	add_child(_perf)


func _make_score_label(red: bool) -> Label:
	if red:
		_score_red = UIStyle.label("0", 22, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		_score_red.custom_minimum_size = Vector2(52, 0)
		return _score_red
	_score_blue = UIStyle.label("0", 22, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_score_blue.custom_minimum_size = Vector2(52, 0)
	return _score_blue


func _touch_button(text: String, accent: Color, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", UIStyle.WHITE)
	b.add_theme_color_override("font_pressed_color", accent)
	b.add_theme_stylebox_override("normal", UIStyle.stylebox(Color(0.05, 0.05, 0.06, 0.72), Color(accent.r, accent.g, accent.b, 0.55), 200, 2, 8))
	b.add_theme_stylebox_override("hover", UIStyle.stylebox(Color(0.09, 0.09, 0.11, 0.82), Color(accent.r, accent.g, accent.b, 0.9), 200, 2, 8))
	b.add_theme_stylebox_override("pressed", UIStyle.stylebox(Color(accent.r * 0.3, accent.g * 0.3, accent.b * 0.3, 0.9), accent, 200, 3, 8))
	b.add_theme_stylebox_override("disabled", UIStyle.stylebox(Color(0.03, 0.03, 0.03, 0.5), Color(1, 1, 1, 0.1), 200, 2, 8))
	return b


func _process(delta: float) -> void:
	if hitmarker_time > 0.0:
		hitmarker_time = maxf(0.0, hitmarker_time - delta)
	if damage_flash > 0.0:
		damage_flash = maxf(0.0, damage_flash - delta * 2.2)
	if _reload_remaining > 0.0:
		_reload_remaining = maxf(0.0, _reload_remaining - delta)
		_reload_label.text = "RELOADING %.1fs" % _reload_remaining
		if _reload_remaining <= 0.0:
			_reload_label.text = ""
	if bool(SettingsStore.get_value("show_perf_overlay")) != _perf.visible:
		_perf.visible = not _perf.visible
		_perf.visible_overlay = _perf.visible
	if _draw_layer != null:
		_draw_layer.queue_redraw()


func _draw_overlay() -> void:
	var size := _draw_layer.size
	var center := size * 0.5

	# Damage flash (red vignette bars at screen edges).
	if damage_flash > 0.0:
		var c := Color(1.0, 0.1, 0.1, 0.28 * damage_flash)
		_draw_layer.draw_rect(Rect2(0, 0, size.x, 70), c)
		_draw_layer.draw_rect(Rect2(0, size.y - 70, size.x, 70), c)

	# Target indicators for registered players (active + non-active).
	for ind in indicators:
		var pos: Vector2 = ind.get("pos", Vector2.ZERO)
		var col: Color = ind.get("color", UIStyle.WHITE)
		var label_text: String = str(ind.get("label", ""))
		var target: bool = bool(ind.get("target", false))
		var box_w := 74.0
		var box_h := 150.0
		var rect := Rect2(pos - Vector2(box_w, box_h) * 0.5, Vector2(box_w, box_h))
		var col_a := Color(col.r, col.g, col.b, 0.95 if target else 0.45)
		# Corner brackets
		var corner := 14.0
		for corner_pts in [
			[Vector2(rect.position.x, rect.position.y), Vector2(1, 1)],
			[Vector2(rect.end.x, rect.position.y), Vector2(-1, 1)],
			[Vector2(rect.position.x, rect.end.y), Vector2(1, -1)],
			[Vector2(rect.end.x, rect.end.y), Vector2(-1, -1)],
		]:
			var p: Vector2 = corner_pts[0]
			var d: Vector2 = corner_pts[1]
			_draw_layer.draw_line(p, p + Vector2(corner * d.x, 0), col_a, 2.0)
			_draw_layer.draw_line(p, p + Vector2(0, corner * d.y), col_a, 2.0)
		var font := ThemeDB.fallback_font
		_draw_layer.draw_string(font, Vector2(pos.x - box_w * 0.7, rect.position.y - 8), label_text, HORIZONTAL_ALIGNMENT_CENTER, box_w * 1.4, 14, col_a)
		if ind.has("health") and target:
			var hp: float = clampf(float(ind["health"]), 0.0, 1.0)
			_draw_layer.draw_rect(Rect2(rect.position.x, rect.end.y + 4, box_w, 5), Color(0, 0, 0, 0.6))
			_draw_layer.draw_rect(Rect2(rect.position.x, rect.end.y + 4, box_w * hp, 5), col_a)

	# Crosshair
	var ch_col := Color(crosshair_color.r, crosshair_color.g, crosshair_color.b, 0.9)
	var gap := 9.0
	var length := 12.0
	_draw_layer.draw_line(center + Vector2(-gap - length, 0), center + Vector2(-gap, 0), ch_col, 2.0)
	_draw_layer.draw_line(center + Vector2(gap, 0), center + Vector2(gap + length, 0), ch_col, 2.0)
	_draw_layer.draw_line(center + Vector2(0, -gap - length), center + Vector2(0, -gap), ch_col, 2.0)
	_draw_layer.draw_line(center + Vector2(0, gap), center + Vector2(0, gap + length), ch_col, 2.0)
	_draw_layer.draw_circle(center, 2.0, ch_col)

	# Hit marker
	if hitmarker_time > 0.0:
		var hm_col := Color(1.0, 0.25, 0.25, clampf(hitmarker_time * 4.0, 0.0, 1.0)) if hitmarker_kill else Color(1, 1, 1, clampf(hitmarker_time * 4.0, 0.0, 1.0))
		var r1 := 8.0
		var r2 := 20.0
		for dir in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_draw_layer.draw_line(center + dir * r1, center + dir * r2, hm_col, 2.5 if hitmarker_kill else 2.0)


## ---- Public HUD API ---------------------------------------------------------

func set_vitals(health: float, shield: float, max_health: float = 100.0, max_shield: float = 50.0) -> void:
	_health_bar.max_value = max_health
	_health_bar.value = health
	_shield_bar.max_value = max_shield
	_shield_bar.value = shield
	_health_text.text = str(int(ceil(health)))
	var hc := UIStyle.WHITE if health > 35.0 else UIStyle.RED
	_health_bar.modulate = hc
	_shield_bar.modulate = UIStyle.BLUE if shield > 0.0 else UIStyle.DIM


func set_weapon(weapon_id: String, ammo: int, magazine: int, reloading: bool = false, reload_remaining: float = 0.0) -> void:
	var w := WeaponDB.get_weapon(weapon_id)
	weapon_color = w["color"]
	_weapon_style.text = str(w["short"])
	_weapon_style.add_theme_color_override("font_color", weapon_color)
	_weapon_name.text = str(w["name"])
	_ammo_label.text = "%d / %d" % [ammo, magazine]
	_ammo_label.add_theme_color_override("font_color", UIStyle.RED if ammo <= maxi(1, int(magazine * 0.2)) else UIStyle.WHITE)
	_reload_total = float(w["reload_time"])
	if reloading:
		_reload_remaining = reload_remaining
		_reload_label.text = "RELOADING %.1fs" % reload_remaining
	else:
		_reload_label.text = ""
		_reload_remaining = 0.0
	_fire_button.modulate = Color(1, 1, 1, 0.45 if reloading or ammo <= 0 else 1.0)


func set_scores(red: int, blue: int, mode: int) -> void:
	_score_red.text = str(red)
	_score_blue.text = str(blue)
	_mode_label.text = str(AtlasConstants.MODE_NAMES.get(mode, "MATCH")).to_upper()


func set_timer(text: String) -> void:
	_timer_label.text = text


func set_target_lock(target_name: String, distance_m: float, locked: bool) -> void:
	if _target_lock_label == null:
		return
	if locked:
		_target_lock_label.text = "DRONE LOCK  /  %s  /  %.1f M" % [target_name.to_upper(), distance_m]
		_target_lock_label.add_theme_color_override("font_color", UIStyle.GREEN)
	else:
		_target_lock_label.text = "VIRTUAL TARGET  /  SCANNING"
		_target_lock_label.add_theme_color_override("font_color", UIStyle.DIM)


func set_status(text: String, color: Color = UIStyle.MUTED) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", color)


func show_hitmarker(kill: bool = false) -> void:
	hitmarker_time = 0.28
	hitmarker_kill = kill
	Sound.play("hitmarker", -8.0, 1.3 if kill else 1.0, 40)


func show_damage_flash() -> void:
	damage_flash = 1.0


func add_feed(text: String, color: Color = UIStyle.WHITE) -> void:
	var l := UIStyle.label(text, 15, color, HORIZONTAL_ALIGNMENT_RIGHT)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	_feed_box.add_child(l)
	if _feed_box.get_child_count() > 5:
		_feed_box.get_child(0).queue_free()
	get_tree().create_timer(4.5).timeout.connect(func():
		if is_instance_valid(l):
			l.queue_free()
	)


func show_message(text: String, duration: float = 0.0) -> void:
	_message_label.text = text
	if duration > 0.0:
		get_tree().create_timer(duration).timeout.connect(func():
			if _message_label.text == text:
				_message_label.text = ""
		)


func set_indicators(list: Array) -> void:
	indicators = list


func flash_ammo_empty() -> void:
	_ammo_label.add_theme_color_override("font_color", UIStyle.AMBER)

## Futás közbeni elrendezés: nagy gombok a hüvelykujjak alatt, a kép közepe szabad.
func _layout_mobile() -> void:
	var lefty: bool = SettingsStore.get_value("left_handed") == true
	var fx := 0.0 if lefty else 1.0
	_place(_fire_button, Vector2(fx, 1), Vector2(-240 if fx == 1.0 else 40, -240), Vector2(200, 200))
	_place(_reload_button, Vector2(fx, 1), Vector2(-390 if fx == 1.0 else 260, -170), Vector2(130, 130))
	_place(_ammo_label, Vector2(fx, 1), Vector2(-240 if fx == 1.0 else 40, -320), Vector2(200, 64))
	_place(_health_text, Vector2(1.0 - fx, 1), Vector2(40 if fx == 1.0 else -340, -126), Vector2(300, 60))
	_place(_health_bar, Vector2(1.0 - fx, 1), Vector2(40 if fx == 1.0 else -340, -62), Vector2(300, 18))
	_place(_shield_bar, Vector2(1.0 - fx, 1), Vector2(40 if fx == 1.0 else -340, -36), Vector2(300, 8))
	_place(_timer_label, Vector2(0.5, 0), Vector2(-90, 18), Vector2(180, 48))
	_place(_score_red, Vector2(0.5, 0), Vector2(-180, 18), Vector2(80, 48))
	_place(_score_blue, Vector2(0.5, 0), Vector2(100, 18), Vector2(80, 48))
	_place(_pause_button, Vector2(1, 0), Vector2(-112, 24), Vector2(80, 80))
	_place(_feed_box, Vector2(0, 0), Vector2(32, 28), Vector2(320, 140))
	_root_margin.hide()
	_health_text.add_theme_font_size_override("font_size", 48)
	_ammo_label.add_theme_font_size_override("font_size", 52)
	_timer_label.add_theme_font_size_override("font_size", 36)
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_health_bar.show_percentage = false
	_shield_bar.show_percentage = false
	for b in [_fire_button, _reload_button, _pause_button]:
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb := StyleBoxFlat.new()
			var main: bool = b == _fire_button
			sb.bg_color = Color(0.91, 0.63, 0.35, 0.95 if state == "pressed" else 0.7) if main else Color(0.04, 0.035, 0.03, 0.55)
			sb.set_corner_radius_all(100)
			sb.corner_detail = 20
			sb.draw_center = true
			sb.anti_aliasing_size = 1.5
			sb.set_border_width_all(3)
			sb.border_color = Color(1, 0.96, 0.9, 0.7)
			b.add_theme_stylebox_override(state, sb)
		b.add_theme_font_size_override("font_size", 40 if b == _fire_button else 24)

func _place(c: Control, anchor: Vector2, pos: Vector2, dim: Vector2) -> void:
	c.get_parent().remove_child(c)
	add_child(c)
	c.custom_minimum_size = Vector2.ZERO
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = pos.x
	c.offset_top = pos.y
	c.offset_right = pos.x + dim.x
	c.offset_bottom = pos.y + dim.y
