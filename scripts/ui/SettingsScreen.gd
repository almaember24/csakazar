extends Control
## Settings screen: performance, audio, controls, network, AR diagnostics.

signal back_pressed

var _rows: VBoxContainer
var _ar_info: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.material = UIStyle.backdrop()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := UIStyle.vbox(0)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var top := TopBar.new("SETTINGS", "v%s" % AtlasConstants.GAME_VERSION)
	top.back_pressed.connect(func(): back_pressed.emit())
	root.add_child(top)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var margin := UIStyle.margin(18, 14, 18, 14)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	var col := UIStyle.vbox(12)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(col)

	# --- Performance card
	col.add_child(_section("PERFORMANCE"))
	var perf_card := UIStyle.panel(Color(UIStyle.WHITE.r, UIStyle.WHITE.g, UIStyle.WHITE.b, 0.1), 16)
	perf_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(perf_card)
	_rows = UIStyle.vbox(10)
	perf_card.add_child(_rows)

	_add_cycle("QUALITY LEVEL", "quality", ["LOW", "MEDIUM", "HIGH", "ULTRA"])
	_add_toggle("DYNAMIC RESOLUTION", "dynamic_resolution")
	_add_toggle("SHOW PERFORMANCE MONITOR", "show_perf_overlay")
	_add_cycle("AI INFERENCE TARGET", "inference_fps", [8, 12, 15, 20, 25, 30], " FPS")
	_add_cycle("LOOK SENSITIVITY", "look_sensitivity", [0.5, 0.75, 1.0, 1.25, 1.5, 2.0], "x")
	_add_toggle("HAPTICS", "haptics")
	_add_toggle("LEFT-HANDED CONTROLS", "left_handed")

	col.add_child(_section("AUDIO"))
	var audio_card := UIStyle.panel(Color(UIStyle.WHITE.r, UIStyle.WHITE.g, UIStyle.WHITE.b, 0.1), 16)
	audio_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(audio_card)
	var audio_box := UIStyle.vbox(10)
	audio_card.add_child(audio_box)
	_rows = audio_box
	_add_cycle("MASTER VOLUME", "master_volume", [0.0, 0.25, 0.5, 0.75, 1.0], "%", true)
	_add_cycle("SFX VOLUME", "sfx_volume", [0.0, 0.25, 0.5, 0.75, 1.0], "%", true)
	_add_cycle("AMBIENT VOLUME", "music_volume", [0.0, 0.25, 0.5, 0.75, 1.0], "%", true)

	col.add_child(_section("NETWORK"))
	var net_card := UIStyle.panel(Color(UIStyle.BLUE.r, UIStyle.BLUE.g, UIStyle.BLUE.b, 0.35), 16)
	net_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(net_card)
	var net_box := UIStyle.vbox(8)
	net_card.add_child(net_box)
	net_box.add_child(UIStyle.label("SERVER URL (leave empty for default)", 12, UIStyle.MUTED))
	var url_edit := LineEdit.new()
	url_edit.text = str(SettingsStore.get_value("server_url"))
	url_edit.placeholder_text = AtlasConstants.DEFAULT_SERVER_URL
	url_edit.custom_minimum_size = Vector2(0, 48)
	url_edit.add_theme_font_size_override("font_size", 14)
	url_edit.add_theme_stylebox_override("normal", UIStyle.stylebox(UIStyle.BG_PANEL_LIGHT, Color(1, 1, 1, 0.15), 6, 1, 10))
	net_box.add_child(url_edit)
	var url_save := UIStyle.small_button("SAVE SERVER URL", UIStyle.BLUE)
	url_save.pressed.connect(func():
		SettingsStore.set_value("server_url", url_edit.text.strip_edges())
		url_edit.text = str(SettingsStore.get_value("server_url"))
		Sound.play_ui("ui_confirm")
	)
	net_box.add_child(url_save)

	col.add_child(_section("AR / DEVICE DIAGNOSTICS"))
	var ar_card := UIStyle.panel(Color(UIStyle.GREEN.r, UIStyle.GREEN.g, UIStyle.GREEN.b, 0.3), 16)
	ar_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(ar_card)
	_ar_info = UIStyle.label("", 13, UIStyle.WHITE)
	_ar_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ar_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ar_card.add_child(_ar_info)
	col.add_child(UIStyle.spacer(20))
	_refresh_ar_info()


func _section(text: String) -> Label:
	return UIStyle.label(text, 13, UIStyle.MUTED)


func _add_cycle(title: String, key: String, options: Array, suffix: String = "", percent: bool = false) -> void:
	var row := UIStyle.hbox(10)
	var l := UIStyle.label(title, 15, UIStyle.WHITE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var btn := UIStyle.small_button("", UIStyle.WHITE)
	btn.custom_minimum_size = Vector2(120, 44)
	row.add_child(btn)
	_rows.add_child(row)
	var update_label := func():
		var cur: Variant = SettingsStore.get_value(key)
		if percent:
			btn.text = "%d%%" % int(round(float(cur) * 100.0))
		elif typeof(cur) == TYPE_INT or typeof(cur) == TYPE_FLOAT:
			btn.text = "%s%s" % [str(cur), suffix]
		else:
			btn.text = str(cur)
	update_label.call()
	btn.pressed.connect(func():
		var cur: Variant = SettingsStore.get_value(key)
		var idx := 0
		for i in range(options.size()):
			if is_equal_approx(float(options[i]), float(cur)):
				idx = i
				break
		idx = (idx + 1) % options.size()
		SettingsStore.set_value(key, options[idx])
		update_label.call()
		Sound.play_ui("ui_click")
		if key == "quality":
			PerfGovernor.apply_quality_settings()
	)


func _add_toggle(title: String, key: String) -> void:
	var row := UIStyle.hbox(10)
	var l := UIStyle.label(title, 15, UIStyle.WHITE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var btn := UIStyle.small_button("", UIStyle.WHITE)
	btn.custom_minimum_size = Vector2(120, 44)
	row.add_child(btn)
	_rows.add_child(row)
	var update_label := func():
		btn.text = "ON" if bool(SettingsStore.get_value(key)) else "OFF"
		btn.add_theme_color_override("font_color", UIStyle.GREEN if bool(SettingsStore.get_value(key)) else UIStyle.MUTED)
	update_label.call()
	btn.pressed.connect(func():
		SettingsStore.set_value(key, not bool(SettingsStore.get_value(key)))
		update_label.call()
		Sound.play_ui("ui_click")
	)


func _refresh_ar_info() -> void:
	if _ar_info == null:
		return
	var info := PlatformAR.get_platform_info()
	var caps := PlatformAR.get_capabilities()
	var lines := [
		"BACKEND       %s" % str(info.get("backend", "none")),
		"REAL AR       %s" % ("YES" if bool(info.get("real_ar", false)) else "NO (practice fallback)"),
		"DEVICE        %s" % str(info.get("device", "unknown")),
		"OS            %s" % str(info.get("os", "unknown")),
		"CAPABILITIES  %s" % JSON.stringify(caps),
		"AI BACKEND    %s" % VisionService.backend_name,
		"GODOT         %s" % str(info.get("godot_version", "")),
	]
	if info.get("temperature_c") != null:
		lines.append("TEMPERATURE   %.1f C" % float(info["temperature_c"]))
	_ar_info.text = "\n".join(lines)
