extends Control
## Leaderboard screen. Reads global top players from the backend.

signal back_pressed

var _list: VBoxContainer
var _status: Label
var _entries: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.material = UIStyle.backdrop()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := UIStyle.vbox(0)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var top := TopBar.new("LEADERBOARD", "GLOBAL TOP 25")
	top.back_pressed.connect(func(): back_pressed.emit())
	root.add_child(top)
	_status = UIStyle.label("LOADING…", 14, UIStyle.AMBER)
	var sm := UIStyle.margin(18, 8, 18, 4)
	sm.add_child(_status)
	root.add_child(sm)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var margin := UIStyle.margin(16, 8, 16, 16)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	_list = UIStyle.vbox(6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(_list)

	Net.message_received.connect(_on_message)
	_load()


func _load() -> void:
	if Net.is_connected_to_server() and Net.is_authenticated:
		Net.request_leaderboard(25)
	elif Net.is_connected_to_server():
		Net.authenticate_guest()
		get_tree().create_timer(0.8).timeout.connect(func(): Net.request_leaderboard(25))
	else:
		Net.connect_to_server()
		get_tree().create_timer(1.6).timeout.connect(func():
			if Net.is_connected_to_server() and not Net.is_authenticated:
				Net.authenticate_guest()
			if Net.is_connected_to_server():
				Net.request_leaderboard(25)
			else:
				_status.text = "CANNOT REACH THE SERVER. CHECK YOUR CONNECTION."
				_status.add_theme_color_override("font_color", UIStyle.RED)
		)


func _on_message(type: String, payload: Dictionary) -> void:
	if type == AtlasProtocol.S_LEADERBOARD:
		_entries = payload.get("entries", [])
		_status.text = "" if not _entries.is_empty() else "NO RANKED PLAYERS YET. PLAY A MATCH TO GET ON THE BOARD."
		if _entries.is_empty():
			_status.add_theme_color_override("font_color", UIStyle.MUTED)
		_render()
	elif type == AtlasProtocol.S_AUTH_OK:
		Net.request_leaderboard(25)
	elif type == AtlasProtocol.S_ERROR:
		_status.text = "ERROR: %s" % str(payload.get("message", "unknown"))
		_status.add_theme_color_override("font_color", UIStyle.RED)


func _render() -> void:
	for c in _list.get_children():
		c.queue_free()
	var my_id := str(ProfileStore.profile["player_id"])
	for i in range(_entries.size()):
		var e: Dictionary = _entries[i]
		var card := UIStyle.panel(Color(UIStyle.AMBER.r, UIStyle.AMBER.g, UIStyle.AMBER.b, 0.5) if i < 3 else Color(1, 1, 1, 0.08), 12)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := UIStyle.hbox(10)
		card.add_child(row)
		var rank := UIStyle.label("#%d" % (i + 1), 20, UIStyle.AMBER if i < 3 else UIStyle.MUTED)
		rank.custom_minimum_size = Vector2(46, 0)
		row.add_child(rank)
		var name_lbl := UIStyle.label(str(e.get("name", "PLAYER")), 18, UIStyle.WHITE)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)
		if str(e.get("player_id", "")) == my_id:
			row.add_child(UIStyle.chip("YOU", UIStyle.BLUE))
		row.add_child(UIStyle.label("LV %d" % int(e.get("level", 1)), 13, UIStyle.MUTED))
		var kd := float(e.get("kills", 0)) / maxf(1.0, float(e.get("deaths", 0)))
		row.add_child(UIStyle.label("%d K  ·  %.2f K/D" % [int(e.get("kills", 0)), kd], 14, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_RIGHT))
		_list.add_child(card)


func entries() -> Array:
	return _entries
