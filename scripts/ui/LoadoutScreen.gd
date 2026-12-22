extends Control
## Loadout screen: 5 weapons with stats. Selection is saved to the profile.

signal back_pressed

var _cards: Dictionary = {}
var _detail_title: Label
var _detail_desc: Label
var _detail_stats: VBoxContainer
var _selected: String = "rifle"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_selected = GameState.selected_weapon
	var bg := ColorRect.new()
	bg.material = UIStyle.backdrop()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := UIStyle.vbox(0)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var top := TopBar.new("LOADOUT", "SELECT PRIMARY WEAPON")
	top.back_pressed.connect(func(): back_pressed.emit())
	root.add_child(top)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var margin := UIStyle.margin(16, 14, 16, 14)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	var col := UIStyle.vbox(14)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(col)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(grid)

	for id in WeaponDB.all_ids():
		var w := WeaponDB.get_weapon(id)
		var accent: Color = w["color"]
		var card := UIStyle.panel(Color(accent.r, accent.g, accent.b, 0.35), 14)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cv := UIStyle.vbox(6)
		card.add_child(cv)
		cv.add_child(UIStyle.label(str(w["short"]), 20, UIStyle.WHITE))
		cv.add_child(UIStyle.label(str(w["name"]), 11, UIStyle.MUTED))
		var pick := UIStyle.small_button("EQUIPPED" if id == _selected else "EQUIP", accent)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var weapon_id: String = id
		pick.pressed.connect(func(): _select(weapon_id))
		cv.add_child(pick)
		var btn := Button.new()
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(btn)
		grid.add_child(card)
		_cards[id] = {"card": card, "button": pick, "accent": accent}

	var detail := UIStyle.panel(Color(1, 1, 1, 0.1), 18)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(detail)
	var dv := UIStyle.vbox(10)
	detail.add_child(dv)
	_detail_title = UIStyle.label("", 24, UIStyle.WHITE)
	dv.add_child(_detail_title)
	_detail_desc = UIStyle.label("", 15, UIStyle.MUTED)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_child(_detail_desc)
	_detail_stats = UIStyle.vbox(8)
	dv.add_child(_detail_stats)
	_render_detail()


func _select(id: String) -> void:
	_selected = id
	ProfileStore.set_loadout(id)
	Sound.play_ui("ui_confirm")
	for wid in _cards.keys():
		var accent: Color = _cards[wid]["accent"]
		var b: Button = _cards[wid]["button"]
		b.text = "EQUIPPED" if wid == id else "EQUIP"
		b.add_theme_stylebox_override("normal", UIStyle.stylebox(UIStyle.BG_PANEL_LIGHT if wid == id else UIStyle.BG_PANEL, Color(accent.r, accent.g, accent.b, 0.9 if wid == id else 0.3), 6, 2 if wid == id else 1, 16))
	_render_detail()


func _stat_row(name_text: String, value: float, max_value: float, suffix: String, color: Color) -> void:
	var row := UIStyle.hbox(10)
	var l := UIStyle.label(name_text, 13, UIStyle.MUTED)
	l.custom_minimum_size = Vector2(110, 0)
	row.add_child(l)
	var bar := UIStyle.progress_bar(color, 10)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = max_value
	bar.value = clampf(value, 0.0, max_value)
	row.add_child(bar)
	var v := UIStyle.label("%s%s" % [str(snappedf(value, 0.1)), suffix], 13, UIStyle.WHITE)
	v.custom_minimum_size = Vector2(64, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	_detail_stats.add_child(row)


func _render_detail() -> void:
	var w := WeaponDB.get_weapon(_selected)
	var accent: Color = w["color"]
	_detail_title.text = str(w["name"])
	_detail_title.add_theme_color_override("font_color", UIStyle.WHITE)
	_detail_desc.text = str(w["description"])
	for c in _detail_stats.get_children():
		c.queue_free()
	_stat_row("DAMAGE", float(w["damage"]) * float(w["pellets"]), 120.0, "", accent)
	_stat_row("FIRE RATE", float(w["fire_rate"]), 12.0, "/s", accent)
	_stat_row("SHIELD DMG", float(w["shield_damage"]) * float(w["pellets"]), 100.0, "", accent)
	_stat_row("RANGE", float(w["max_range"]), 120.0, "m", accent)
	_stat_row("MAGAZINE", float(w["magazine"]), 50.0, "", accent)
	_stat_row("RELOAD", float(w["reload_time"]), 3.0, "s", accent)
	_detail_stats.add_child(UIStyle.label("DPS %.1f  ·  PELLETS %d  ·  SPREAD %.1f°  ·  PROJECTILE SPEED %.0f m/s" % [WeaponDB.damage_per_second(_selected), int(w["pellets"]), float(w["spread"]), float(w["projectile_speed"])], 12, UIStyle.DIM))
