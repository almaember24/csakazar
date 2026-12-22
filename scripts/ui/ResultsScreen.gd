extends Control
## Match results screen.

signal continue_pressed

var _summary: Dictionary = {}


func setup(summary: Dictionary) -> void:
	_summary = summary


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.material = UIStyle.backdrop()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := UIStyle.vbox(0)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var top := TopBar.new("MATCH RESULTS", str(_summary.get("mode", "")).to_upper())
	top.back_pressed.connect(func(): continue_pressed.emit())
	root.add_child(top)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var margin := UIStyle.margin(18, 14, 18, 18)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	var col := UIStyle.vbox(14)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(col)

	var win := bool(_summary.get("win", false))
	var headline := "VICTORY" if win else "DEFEAT"
	var head_color := UIStyle.GREEN if win else UIStyle.RED
	var headline_lbl := UIStyle.title(headline, 48)
	headline_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	headline_lbl.add_theme_color_override("font_color", head_color)
	col.add_child(headline_lbl)

	var sub_text := "PRACTICE RANGE SESSION" if str(_summary.get("mode", "")) == "practice" else str(AtlasConstants.MODE_NAMES.get(AtlasConstants.mode_from_string(str(_summary.get("mode", "tdm"))), "MATCH")).to_upper()
	col.add_child(UIStyle.label(sub_text, 14, UIStyle.MUTED, HORIZONTAL_ALIGNMENT_CENTER))

	# Team score strip (online matches)
	if _summary.has("team_scores"):
		var ts: Dictionary = _summary["team_scores"]
		var strip := UIStyle.hbox(12)
		strip.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(strip)
		var red_card := UIStyle.panel(Color(UIStyle.RED.r, UIStyle.RED.g, UIStyle.RED.b, 0.5), 14)
		red_card.custom_minimum_size = Vector2(150, 0)
		red_card.add_child(UIStyle.label("RED  %d" % int(ts.get("red", 0)), 26, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
		strip.add_child(red_card)
		var blue_card := UIStyle.panel(Color(UIStyle.BLUE.r, UIStyle.BLUE.g, UIStyle.BLUE.b, 0.5), 14)
		blue_card.custom_minimum_size = Vector2(150, 0)
		blue_card.add_child(UIStyle.label("BLUE  %d" % int(ts.get("blue", 0)), 26, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
		strip.add_child(blue_card)

	# Personal stats
	var stats_card := UIStyle.panel(Color(1, 1, 1, 0.1), 18)
	stats_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(stats_card)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 10)
	stats_card.add_child(grid)
	var duration := float(_summary.get("duration", 0.0))
	var rows := [
		["ELIMINATIONS", str(int(_summary.get("kills", 0)))],
		["DEATHS", str(int(_summary.get("deaths", 0)))],
		["ASSISTS", str(int(_summary.get("assists", 0)))],
		["SCORE", str(int(_summary.get("score", 0)))],
		["ACCURACY", "%.0f%%" % (100.0 * float(_summary.get("accuracy", 0.0)))],
		["BEST STREAK", "x%d" % int(_summary.get("best_streak", 0))],
		["DURATION", "%02d:%02d" % [int(duration) / 60, int(duration) % 60]],
		["MODE", "ONLINE AR" if bool(_summary.get("online", false)) else "NON-AR PRACTICE"],
	]
	for row in rows:
		var k := UIStyle.label(row[0], 14, UIStyle.MUTED)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(k)
		grid.add_child(UIStyle.label(row[1], 22, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_RIGHT))

	# Scoreboard for online matches
	var players: Array = _summary.get("players", [])
	if not players.is_empty():
		col.add_child(UIStyle.label("SCOREBOARD", 13, UIStyle.MUTED))
		players.sort_custom(func(a, b): return int(a.get("score", a.get("kills", 0))) > int(b.get("score", b.get("kills", 0))))
		for p in players:
			var card := UIStyle.panel(Color(1, 1, 1, 0.06), 10)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var row := UIStyle.hbox(10)
			card.add_child(row)
			var team_col := AtlasConstants.team_color(int(p.get("team", -1)))
			var name_lbl := UIStyle.label(str(p.get("name", "PLAYER")), 16, team_col)
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name_lbl)
			row.add_child(UIStyle.label("%d / %d / %d" % [int(p.get("kills", 0)), int(p.get("deaths", 0)), int(p.get("assists", 0))], 14, UIStyle.WHITE))
			row.add_child(UIStyle.label(str(int(p.get("score", 0))), 16, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_RIGHT))
			col.add_child(card)

	col.add_child(UIStyle.spacer(8))
	var cont := UIStyle.button("CONTINUE", UIStyle.WHITE, 60)
	cont.pressed.connect(func():
		Sound.play_ui("ui_confirm")
		continue_pressed.emit()
	)
	col.add_child(cont)
