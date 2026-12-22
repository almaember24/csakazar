extends Control
## Player profile: guest name, stats, leaderboard button.

signal back_pressed
signal open_leaderboard

var _name_edit: LineEdit
var _stats_box: VBoxContainer
var _status: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.material = UIStyle.backdrop()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := UIStyle.vbox(0)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var top := TopBar.new("PROFILE", "GUEST ACCOUNT — NO PERSONAL DATA")
	top.back_pressed.connect(func(): back_pressed.emit())
	root.add_child(top)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var margin := UIStyle.margin(18, 16, 18, 16)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	var col := UIStyle.vbox(14)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(col)

	# Identity card
	var id_card := UIStyle.panel(Color(UIStyle.WHITE.r, UIStyle.WHITE.g, UIStyle.WHITE.b, 0.12), 18)
	id_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(id_card)
	var id_box := UIStyle.vbox(10)
	id_card.add_child(id_box)
	id_box.add_child(UIStyle.label("CALLSIGN", 13, UIStyle.MUTED))
	_name_edit = LineEdit.new()
	_name_edit.text = str(ProfileStore.profile["name"])
	_name_edit.max_length = 14
	_name_edit.custom_minimum_size = Vector2(0, 52)
	_name_edit.add_theme_font_size_override("font_size", 22)
	_name_edit.add_theme_stylebox_override("normal", UIStyle.stylebox(UIStyle.BG_PANEL_LIGHT, Color(1, 1, 1, 0.15), 6, 1, 12))
	_name_edit.add_theme_stylebox_override("focus", UIStyle.stylebox(UIStyle.BG_PANEL_LIGHT, UIStyle.WHITE, 6, 2, 12))
	id_box.add_child(_name_edit)
	var save_row := UIStyle.hbox(10)
	var save_btn := UIStyle.small_button("SAVE NAME", UIStyle.WHITE)
	save_btn.pressed.connect(_on_save_name)
	save_row.add_child(save_btn)
	id_box.add_child(save_row)
	id_box.add_child(UIStyle.label("ID  %s" % str(ProfileStore.profile["player_id"]), 12, UIStyle.DIM))
	_status = UIStyle.label("", 13, UIStyle.GREEN)
	id_box.add_child(_status)

	# Level card
	var lvl_card := UIStyle.panel(Color(UIStyle.AMBER.r, UIStyle.AMBER.g, UIStyle.AMBER.b, 0.35), 18)
	lvl_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(lvl_card)
	var lvl_box := UIStyle.vbox(8)
	lvl_card.add_child(lvl_box)
	var lvl_head := UIStyle.hbox(10)
	var lvl_label := UIStyle.label("LEVEL %d" % int(ProfileStore.profile["level"]), 26, UIStyle.WHITE)
	lvl_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvl_head.add_child(lvl_label)
	lvl_head.add_child(UIStyle.label("%d XP" % int(ProfileStore.profile["xp"]), 14, UIStyle.MUTED))
	lvl_box.add_child(lvl_head)
	var xp_bar := UIStyle.progress_bar(UIStyle.AMBER, 12)
	xp_bar.max_value = 500
	xp_bar.value = int(ProfileStore.profile["xp"]) % 500
	lvl_box.add_child(xp_bar)

	# Stats grid
	_stats_box = UIStyle.vbox(8)
	var stats_card := UIStyle.panel(Color(1, 1, 1, 0.1), 18)
	stats_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(stats_card)
	stats_card.add_child(_stats_box)

	var lb := UIStyle.button("LEADERBOARD", UIStyle.BLUE, 54)
	lb.pressed.connect(func():
		Sound.play_ui("ui_click")
		open_leaderboard.emit()
	)
	col.add_child(lb)
	_refresh_stats()


func _refresh_stats() -> void:
	var p := ProfileStore.profile
	for c in _stats_box.get_children():
		c.queue_free()
	_stats_box.add_child(UIStyle.label("COMBAT RECORD", 14, UIStyle.MUTED))
	var rows := [
		["KILLS", str(int(p.get("kills", 0)))],
		["DEATHS", str(int(p.get("deaths", 0)))],
		["ASSISTS", str(int(p.get("assists", 0)))],
		["K / D", "%.2f" % ProfileStore.kd_ratio()],
		["MATCHES", str(int(p.get("matches", 0)))],
		["WINS", str(int(p.get("wins", 0)))],
		["WIN RATE", "%.0f%%" % (100.0 * float(p.get("wins", 0)) / maxf(1.0, float(p.get("matches", 0))))],
	]
	for row in rows:
		var h := UIStyle.hbox(10)
		var k := UIStyle.label(row[0], 15, UIStyle.MUTED)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(k)
		h.add_child(UIStyle.label(row[1], 18, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_RIGHT))
		_stats_box.add_child(h)


func _on_save_name() -> void:
	ProfileStore.set_player_name(_name_edit.text)
	_name_edit.text = str(ProfileStore.profile["name"])
	_status.text = "NAME SAVED"
	Sound.play_ui("ui_confirm")
	if Net.is_connected_to_server() and Net.is_authenticated:
		Net.send_message(AtlasProtocol.C_RENAME, {"name": str(ProfileStore.profile["name"])})
