extends Control
## PLAY screen: choose an online game mode and start matchmaking.

signal back_pressed
signal find_match(mode: int)

const MODES := [
	{"mode": AtlasConstants.GameMode.TEAM_DEATHMATCH, "tag": "5v5  ·  5 MIN", "desc": "RED team against BLUE team. First team to 30 eliminations wins."},
	{"mode": AtlasConstants.GameMode.FREE_FOR_ALL, "tag": "SOLO  ·  5 MIN", "desc": "Every player for themselves. First to 20 eliminations wins."},
	{"mode": AtlasConstants.GameMode.CAPTURE_ZONE, "tag": "TEAM  ·  5 MIN", "desc": "Hold the real-world zone to score. First team to 60 wins."},
	{"mode": AtlasConstants.GameMode.ELIMINATION, "tag": "TEAM  ·  3 MIN", "desc": "No respawns. Last team with a player standing wins."},
]

var _selected_mode: int = AtlasConstants.GameMode.TEAM_DEATHMATCH
var _cards: Dictionary = {}
var _desc_label: Label
var _find_btn: Button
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
	var top := TopBar.new("PLAY", "PUBLIC MATCHMAKING")
	top.back_pressed.connect(func(): back_pressed.emit())
	root.add_child(top)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var margin := UIStyle.margin(16, 14, 16, 16)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	var col := UIStyle.vbox(12)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(col)

	col.add_child(UIStyle.label("GAME MODE", 13, UIStyle.MUTED))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(grid)
	for info in MODES:
		grid.add_child(_make_mode_card(info))

	var detail := UIStyle.panel(Color(UIStyle.BLUE.r, UIStyle.BLUE.g, UIStyle.BLUE.b, 0.35), 16)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(detail)
	var dv := UIStyle.vbox(6)
	detail.add_child(dv)
	_desc_label = UIStyle.label("", 15, UIStyle.WHITE)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_child(_desc_label)

	_status = UIStyle.label("", 14, UIStyle.AMBER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_status)
	if not PlatformAR.is_real_ar():
		_status.text = "This device has no AR support. Online matches need AR for real-player targeting. You can still use PRACTICE."

	_find_btn = UIStyle.button("FIND MATCH", UIStyle.BLUE, 62)
	_find_btn.pressed.connect(func():
		Sound.play_ui("ui_confirm")
		find_match.emit(_selected_mode)
	)
	col.add_child(_find_btn)
	col.add_child(UIStyle.label("Guest account · no sign-up · skill-based queue", 12, UIStyle.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	_select(AtlasConstants.GameMode.TEAM_DEATHMATCH)


func _make_mode_card(info: Dictionary) -> PanelContainer:
	var mode: int = info["mode"]
	var card := UIStyle.panel(Color(1, 1, 1, 0.1), 14)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cv := UIStyle.vbox(4)
	card.add_child(cv)
	var title := UIStyle.label(str(AtlasConstants.MODE_NAMES[mode]).to_upper(), 18, UIStyle.WHITE)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_child(title)
	cv.add_child(UIStyle.label(str(info["tag"]), 12, UIStyle.MUTED))
	var btn := Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.pressed.connect(func(): _select(mode))
	card.add_child(btn)
	_cards[mode] = card
	return card


func _select(mode: int) -> void:
	_selected_mode = mode
	Sound.play_ui("ui_click")
	for m in _cards.keys():
		var accent := UIStyle.BLUE if m == mode else Color(1, 1, 1, 0.08)
		_cards[m].add_theme_stylebox_override("panel", UIStyle.stylebox(UIStyle.BG_PANEL_LIGHT if m == mode else UIStyle.BG_PANEL, accent, 8, 2 if m == mode else 1, 16))
	for info in MODES:
		if int(info["mode"]) == mode:
			_desc_label.text = "%s  —  %s" % [str(AtlasConstants.MODE_NAMES[mode]).to_upper(), str(info["desc"])]


func set_status(text: String) -> void:
	if _status != null:
		_status.text = text


func selected_mode() -> int:
	return _selected_mode
