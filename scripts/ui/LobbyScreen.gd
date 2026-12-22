extends Control
signal back_pressed
signal match_started(match_info: Dictionary)
signal open_leaderboard
const ACCENT := Color("e8a15a")
const GREEN := Color("a8b28c")
var s := RoomSession.new()
var players := {} # id -> ready
var is_host := false
var host_id := ""
var me_ready := false
var scores := {}
var hp := {}
var game: Control
var code_label: Label
var status: Label
var list: GridContainer
var entry: LineEdit
var menu: Control
var room: Control

func _box(bg: Color, border: Color) -> StyleBoxFlat:
	return UIStyle.stylebox(bg, border, 18, 2, 18)

func _label(to: Control, text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	to.add_child(l)
	return l

func _button(to: Control, text: String, action: Callable, color := ACCENT) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 72)
	b.add_theme_font_size_override("font_size", 28)
	b.add_theme_stylebox_override("normal", _box(Color(color, 0.12), color))
	b.add_theme_stylebox_override("hover", _box(Color(color, 0.22), color))
	b.add_theme_stylebox_override("pressed", _box(Color(color, 0.4), color))
	b.pressed.connect(action)
	to.add_child(b)
	return b

func _column(to: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _box(Color(0.09, 0.082, 0.075, 0.6), Color(ACCENT, 0.25)))
	to.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	panel.add_child(v)
	return v

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.material = UIStyle.backdrop()
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_KEEP_SIZE, 48)
	root.add_theme_constant_override("separation", 20)
	add_child(root)
	_label(root, "SQUAD", 44, ACCENT)
	status = _label(root, "Play only in a safe, open area.", 22, GREEN)

	menu = HBoxContainer.new()
	menu.size_flags_vertical = SIZE_EXPAND_FILL
	menu.add_theme_constant_override("separation", 24)
	root.add_child(menu)
	var a := _column(menu)
	_label(a, "HOST", 30)
	_button(a, "CREATE ROOM", func():
		is_host = true
		status.text = "Creating room…"
		s.create_room())
	var b := _column(menu)
	_label(b, "JOIN", 30)
	entry = LineEdit.new()
	entry.placeholder_text = "10-CHARACTER CODE"
	entry.max_length = 10
	entry.custom_minimum_size.y = 72
	entry.add_theme_font_size_override("font_size", 28)
	b.add_child(entry)
	_button(b, "DEPLOY", func():
		if entry.text.strip_edges().length() != 10:
			status.text = "The room code has 10 characters."
			return
		is_host = false
		status.text = "Linking…"
		_show_room(entry.text.to_upper())
		s.join_room(entry.text))

	room = HBoxContainer.new()
	room.size_flags_vertical = SIZE_EXPAND_FILL
	room.add_theme_constant_override("separation", 24)
	room.hide()
	root.add_child(room)
	var c := _column(room)
	_label(c, "ROOM CODE", 24, ACCENT)
	code_label = _label(c, "", 52)
	_button(c, "COPY CODE", func(): DisplayServer.clipboard_set(code_label.text))
	_button(c, "TOGGLE READY", _toggle_ready, GREEN)
	var d := _column(room)
	_label(d, "SQUAD", 24, ACCENT)
	list = GridContainer.new()
	list.columns = 2
	list.add_theme_constant_override("h_separation", 24)
	list.size_flags_vertical = SIZE_EXPAND_FILL
	d.add_child(list)
	_button(d, "START MATCH (HOST)", start_match)

	_button(root, "BACK", func():
		s.leave()
		if room.visible:
			room.hide()
			menu.show()
			players.clear()
			me_ready = false
			status.text = "You left the room."
		else:
			back_pressed.emit())

	add_child(s)
	s.room_created.connect(func(code: String):
		_show_room(code)
		players["host"] = false
		_refresh())
	s.failed.connect(func(r: String):
		if r != "signaling_closed" or players.is_empty():
			status.text = "Error: " + r)
	s.link.peer_open.connect(func(id: String):
		status.text = "P2P link online."
		if is_host:
			players[id] = false
			_sync()
		else:
			host_id = id
			s.link.send(id, {"t": "ready", "v": me_ready}))
	s.link.peer_lost.connect(func(id: String):
		players.erase(id)
		status.text = "A link was lost."
		if is_host:
			_sync()
		else:
			players.clear()
			_refresh())
	s.link.message.connect(func(id: String, m: Dictionary):
		if not is_host and id == host_id and m.get("t") == "start":
			_play(m.get("ids", []), id)
		elif is_host and m.get("t") == "pose" and players.has(id) and m.get("p") is Array and m.p.size() == 3:
			_pose(id, Vector3(m.p[0], m.p[1], m.p[2]))
		elif not is_host and id == host_id and m.get("t") == "at" and m.get("p") is Array:
			_at(str(m.id), Vector3(m.p[0], m.p[1], m.p[2]))
		elif not is_host and id == host_id and m.get("t") == "spot" and game:
			game.waiting = false
		elif is_host and m.get("t") == "hit":
			_hit(id, str(m.get("to", "")))
		elif not is_host and id == host_id and m.get("t") == "board" and m.get("p") is Dictionary:
			hp = m.get("hp", {})
			_board(m.p)
		elif is_host and m.get("t") == "score" and scores.has(id):
			scores[id] = maxi(int(scores[id]), int(m.get("v", 0)))
			_publish()
		elif is_host and m.get("t") == "ready" and players.has(id):
			players[id] = m.get("v") == true
			_sync()
		elif not is_host and id == host_id and m.get("t") == "roster" and m.get("p") is Dictionary:
			players = m.p
			_refresh())

func _show_room(code: String) -> void:
	code_label.text = code
	menu.hide()
	room.show()
	_refresh()

func _toggle_ready() -> void:
	me_ready = not me_ready
	if is_host:
		players["host"] = me_ready
		_sync()
	elif host_id != "":
		s.link.send(host_id, {"t": "ready", "v": me_ready})

func _sync() -> void:
	for id in players:
		if id != "host":
			s.link.send(id, {"t": "roster", "p": players})
	_refresh()

func _refresh() -> void:
	for child in list.get_children():
		child.queue_free()
	for id in players:
		var name_text: String = "HOST" if id == "host" else "OPERATOR " + str(id).left(4)
		_label(list, name_text + ("   ● READY" if players[id] else "   ○ STANDBY"), 20, GREEN if players[id] else Color.WHITE)

func start_match() -> void:
	if not is_host or game or players.size() < 2:
		status.text = "The host can start with at least 2 players."
		return
	for id in players:
		if id != "host" and not players[id]:
			status.text = "Waiting for everyone to be ready."
			return
	scores = {}
	hp = {}
	for id in players:
		scores[id] = 0
		hp[id] = 100
		s.link.send(id, {"t": "start", "ids": players.keys()})
	_play(players.keys(), "host")

func _play(ids: Array, me: String) -> void:
	if game:
		return
	game = preload("res://scripts/ui/ARDrones.gd").new()
	game.time_left = 90.0
	# a kliens a saját azonosítóját a kimaradó elemből tudja meg
	if not is_host:
		me = str(s.my_id)
	game.duel = true
	game.is_host = is_host
	game.waiting = not is_host
	add_child(game)
	game.calibrated.connect(func():
		if is_host:
			for id in scores:
				if id != "host":
					s.link.send(id, {"t": "spot"}))
	game.posed.connect(func(p: Vector3):
		if is_host:
			_pose("host", p)
		else:
			s.link.send(host_id, {"t": "pose", "p": [p.x, p.y, p.z]}))
	game.tagged.connect(func(who: String):
		if is_host:
			_hit("host", who)
		else:
			s.link.send(host_id, {"t": "hit", "to": who}))
	game.scored.connect(func(v: int):
		if is_host:
			scores["host"] = v
			_publish()
		else:
			s.link.send(host_id, {"t": "score", "v": v}))
	game.quit_pressed.connect(func():
		PlatformAR.stop_camera()
		game.queue_free()
		game = null)

func _publish() -> void:
	for id in scores:
		if id != "host":
			s.link.send(id, {"t": "board", "p": scores, "hp": hp})
	_board(scores)

func _board(p: Dictionary) -> void:
	scores = p
	if not game:
		return
	var lines := PackedStringArray()
	for id in p:
		lines.append("%s  KO %d" % ["HOST" if id == "host" else "OPERATOR " + str(id).left(4), int(p[id])] + "   HP %d" % int(hp.get(id, 100)))
	game.rivals = "\n".join(lines)

func _hit(from: String, to: String) -> void:
	if from == to or not hp.has(to) or not scores.has(from):
		return
	hp[to] = int(hp[to]) - 25
	if hp[to] <= 0:
		hp[to] = 100
		scores[from] = int(scores[from]) + 1
	_publish()

func _pose(from: String, p: Vector3) -> void:
	for id in scores:
		if id != "host" and id != from:
			s.link.send(id, {"t": "at", "id": from, "p": [p.x, p.y, p.z]})
	if from != "host":
		_at(from, p)

func _at(id: String, p: Vector3) -> void:
	if game and id != str(s.my_id):
		game.space.others[id] = {"pos": p, "at": Time.get_ticks_msec()}
