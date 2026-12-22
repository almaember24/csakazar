extends Control
## MULTIPLAYER hub: server connection, quick match, create room, join by code,
## room lobby with teams, ready/consent flags and host start.

signal back_pressed
signal match_started(match_info: Dictionary)
signal open_leaderboard

var _status_label: Label
var _body: VBoxContainer
var _mode_select: OptionButton
var _join_edit: LineEdit
var _room: Dictionary = {}
var _in_queue: bool = false
var _queue_mode: int = AtlasConstants.GameMode.TEAM_DEATHMATCH
var _queue_timer: float = 0.0
var _ready_state: bool = false
var _consent: bool = true
var _countdown: float = -1.0
var _countdown_label: Label
var _lobby_box: VBoxContainer
var _menu_box: VBoxContainer
var _auth_name_edit: LineEdit
var _needs_auth: bool = true
var _lan: LanDiscovery
var _lan_list: VBoxContainer
var _lan_status: Label
var _pending_join := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.material = UIStyle.backdrop()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := UIStyle.vbox(0)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var top := TopBar.new("MULTIPLAYER", "")
	top.back_pressed.connect(_on_back)
	root.add_child(top)

	_status_label = UIStyle.label("OFFLINE", 13, UIStyle.AMBER)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var status_margin := UIStyle.margin(16, 6, 16, 4)
	status_margin.add_child(_status_label)
	root.add_child(status_margin)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var margin := UIStyle.margin(16, 8, 16, 16)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	_body = UIStyle.vbox(12)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(_body)

	_build_menu_controls()
	_build_lobby_controls()
	_show_menu()

	Net.message_received.connect(_on_message)
	Net.connected_to_server.connect(_on_connected)
	Net.disconnected_from_server.connect(_on_disconnected)
	Net.connection_failed.connect(_on_failed)
	Net.reconnecting.connect(_on_reconnecting)
	if Net.is_connected_to_server():
		_on_connected()
	else:
		set_process(true)
		if str(SettingsStore.get_value("server_url")) != "":
			_connect_server()
	_lan = LanDiscovery.new()
	add_child(_lan)
	_lan.servers_changed.connect(_on_lan_changed)
	_lan.finished.connect(_on_lan_finished)
	_lan.scan()


func _on_lan_changed(servers: Dictionary) -> void:
	for c in _lan_list.get_children():
		c.queue_free()
	_lan_status.text = "Searching the local network…" if servers.is_empty() else "Tap a room to join:"
	for url in servers:
		var info: Dictionary = servers[url]
		_btn(_lan_list, "CONNECT · %s" % str(info.get("name", url)), UIStyle.WHITE, _use_server.bind(url, ""))
		for room in info.get("rooms", []):
			var text := "JOIN %s · %s · %d/%d" % [room.code, str(room.mode).to_upper(), int(room.players), int(room.max)]
			_btn(_lan_list, text, UIStyle.GREEN, _use_server.bind(url, str(room.code)))


func _on_lan_finished() -> void:
	if _lan.servers.is_empty():
		_lan_status.text = "No LAN server found. Same Wi-Fi? Is the server running?"
	if Net.state == Net.State.DISCONNECTED and str(SettingsStore.get_value("server_url")) == "":
		if _lan.servers.is_empty():
			_connect_server()
		else:
			_use_server(_lan.servers.keys()[0], "")


func _use_server(url: String, code: String) -> void:
	_pending_join = code
	if Net.url == url and Net.is_connected_to_server():
		_join_pending()
		return
	if Net.state != Net.State.DISCONNECTED:
		Net.disconnect_from_server()
	_status_label.text = "CONNECTING TO %s …" % url
	Net.connect_to_server(url)


func _join_pending() -> void:
	if _pending_join != "":
		Net.set_consent(true)
		Net.join_room(_pending_join)
		_pending_join = ""


func _build_menu_controls() -> void:
	_menu_box = UIStyle.vbox(12)
	_menu_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(_menu_box)

	# Local network
	var lan_card := UIStyle.panel(Color(1, 1, 1, 0.1), 16)
	_menu_box.add_child(lan_card)
	var lb := UIStyle.vbox(10)
	lan_card.add_child(lb)
	lb.add_child(UIStyle.label("LAN SERVERS & ROOMS", 18, UIStyle.WHITE))
	_lan_status = UIStyle.label("", 13, UIStyle.MUTED)
	_lan_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.add_child(_lan_status)
	_lan_list = UIStyle.vbox(8)
	lb.add_child(_lan_list)
	_btn(lb, "SEARCH AGAIN", UIStyle.BLUE, func(): _lan.scan())

	# Quick match
	var qm_card := UIStyle.panel(Color(UIStyle.BLUE.r, UIStyle.BLUE.g, UIStyle.BLUE.b, 0.35), 16)
	qm_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_box.add_child(qm_card)
	var qm := UIStyle.vbox(10)
	qm_card.add_child(qm)
	qm.add_child(UIStyle.label("QUICK MATCH", 18, UIStyle.WHITE))
	_mode_select = OptionButton.new()
	_mode_select.custom_minimum_size = Vector2(0, 52)
	_mode_select.focus_mode = Control.FOCUS_NONE
	_mode_select.add_theme_font_size_override("font_size", 17)
	_mode_select.add_theme_stylebox_override("normal", UIStyle.stylebox(UIStyle.BG_PANEL_LIGHT, Color(1, 1, 1, 0.15), 6, 1, 12))
	_mode_select.add_theme_stylebox_override("pressed", UIStyle.stylebox(UIStyle.BG_PANEL_LIGHT, UIStyle.BLUE, 6, 2, 12))
	for mode in [AtlasConstants.GameMode.TEAM_DEATHMATCH, AtlasConstants.GameMode.FREE_FOR_ALL, AtlasConstants.GameMode.CAPTURE_ZONE, AtlasConstants.GameMode.ELIMINATION]:
		_mode_select.add_item(str(AtlasConstants.MODE_NAMES[mode]).to_upper())
	qm.add_child(_mode_select)
	_btn(qm, "FIND PUBLIC MATCH", UIStyle.BLUE, _on_quick_match)
	_btn(qm, "CREATE PUBLIC ROOM", UIStyle.WHITE, func(): _on_create_room(false))
	_btn(qm, "CREATE PRIVATE ROOM", UIStyle.AMBER, func(): _on_create_room(true))

	# Join by code
	var join_card := UIStyle.panel(Color(1, 1, 1, 0.1), 16)
	join_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_box.add_child(join_card)
	var jb := UIStyle.vbox(10)
	join_card.add_child(jb)
	jb.add_child(UIStyle.label("JOIN ROOM", 18, UIStyle.WHITE))
	_join_edit = LineEdit.new()
	_join_edit.placeholder_text = "ROOM CODE OR ID"
	_join_edit.max_length = 12
	_join_edit.custom_minimum_size = Vector2(0, 52)
	_join_edit.add_theme_font_size_override("font_size", 18)
	_join_edit.add_theme_stylebox_override("normal", UIStyle.stylebox(UIStyle.BG_PANEL_LIGHT, Color(1, 1, 1, 0.15), 6, 1, 12))
	jb.add_child(_join_edit)
	_btn(jb, "JOIN ROOM", UIStyle.GREEN, _on_join_room)

	# Player name
	var name_card := UIStyle.panel(Color(1, 1, 1, 0.1), 16)
	name_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_box.add_child(name_card)
	var nb := UIStyle.vbox(10)
	name_card.add_child(nb)
	nb.add_child(UIStyle.label("CALLSIGN", 13, UIStyle.MUTED))
	_auth_name_edit = LineEdit.new()
	_auth_name_edit.text = str(ProfileStore.profile["name"])
	_auth_name_edit.max_length = 14
	_auth_name_edit.custom_minimum_size = Vector2(0, 52)
	_auth_name_edit.add_theme_font_size_override("font_size", 20)
	_auth_name_edit.add_theme_stylebox_override("normal", UIStyle.stylebox(UIStyle.BG_PANEL_LIGHT, Color(1, 1, 1, 0.15), 6, 1, 12))
	nb.add_child(_auth_name_edit)
	_btn(nb, "SAVE CALLSIGN", UIStyle.WHITE, _on_save_name)

	_btn(_menu_box, "LEADERBOARD", UIStyle.BLUE, func(): open_leaderboard.emit())
	_btn(_menu_box, "RECONNECT", UIStyle.MUTED, _connect_server)


func _build_lobby_controls() -> void:
	_lobby_box = UIStyle.vbox(12)
	_lobby_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_box.visible = false
	_body.add_child(_lobby_box)


func _btn(parent: Control, text: String, accent: Color, callback: Callable) -> Button:
	var b := UIStyle.button(text, accent, 56)
	b.pressed.connect(func():
		Sound.play_ui("ui_click")
		callback.call()
	)
	parent.add_child(b)
	return b


func _connect_server() -> void:
	_status_label.text = "CONNECTING TO %s …" % Net.resolve_url()
	_status_label.add_theme_color_override("font_color", UIStyle.AMBER)
	Net.connect_to_server()


func _request_auth() -> void:
	GameState.player_name = str(ProfileStore.profile["name"])
	Net.authenticate_guest()
	_status_label.text = "AUTHENTICATING GUEST…"


func _on_connected() -> void:
	# Auth is sent automatically by the client when a token exists; otherwise ask.
	if Net.is_authenticated:
		_on_authed()
	else:
		_request_auth()


func _on_authed() -> void:
	_join_pending.call_deferred()
	_status_label.text = "ONLINE · GUEST %s · %s" % [str(ProfileStore.profile["name"]), Net.url]
	_status_label.add_theme_color_override("font_color", UIStyle.GREEN)


func _on_reconnecting(attempt: int) -> void:
	_status_label.text = "CONNECTION LOST — RECONNECTING (TRY %d)…" % attempt
	_status_label.add_theme_color_override("font_color", UIStyle.AMBER)


func _on_disconnected(reason: String) -> void:
	_status_label.text = "DISCONNECTED (%s)" % reason
	_status_label.add_theme_color_override("font_color", UIStyle.RED)
	_in_queue = false
	_room = {}
	_show_menu()


func _on_failed(reason: String) -> void:
	_status_label.text = "CANNOT REACH SERVER (%s). CHECK NETWORK OR SET A SERVER URL IN SETTINGS." % reason
	_status_label.add_theme_color_override("font_color", UIStyle.RED)


func _process(delta: float) -> void:
	if _in_queue:
		_queue_timer += delta
		_status_label.text = "SEARCHING FOR A %s MATCH…  %ds" % [str(AtlasConstants.MODE_NAMES.get(_queue_mode, "")).to_upper(), int(_queue_timer)]
		_status_label.add_theme_color_override("font_color", UIStyle.BLUE)
	if _countdown > 0.0:
		_countdown -= delta
		if _countdown_label != null and is_instance_valid(_countdown_label):
			_countdown_label.text = "MATCH STARTS IN %d" % int(ceil(_countdown))
		if _countdown <= 0.0 and _countdown_label != null and is_instance_valid(_countdown_label):
			_countdown_label.text = "STARTING…"


func _on_back() -> void:
	if _in_queue:
		Net.cancel_queue()
		_in_queue = false
	if not _room.is_empty():
		Net.leave_room()
		_room = {}
	back_pressed.emit()


func _on_quick_match() -> void:
	_on_quick_match_with_mode(_mode_select.selected)


func _on_quick_match_with_mode(mode_index: int) -> void:
	if not Net.is_connected_to_server():
		_connect_server()
		return
	var modes := [AtlasConstants.GameMode.TEAM_DEATHMATCH, AtlasConstants.GameMode.FREE_FOR_ALL, AtlasConstants.GameMode.CAPTURE_ZONE, AtlasConstants.GameMode.ELIMINATION]
	if modes.has(mode_index):
		_queue_mode = modes[mode_index]
	else:
		_queue_mode = AtlasConstants.GameMode.TEAM_DEATHMATCH
	_in_queue = true
	_queue_timer = 0.0
	Net.set_consent(true)
	Net.quick_match(_queue_mode, GameState.selected_weapon)


func _on_create_room(is_private: bool) -> void:
	if not Net.is_connected_to_server():
		_connect_server()
		return
	Net.set_consent(true)
	Net.create_room(AtlasConstants.GameMode.TEAM_DEATHMATCH, is_private, 8, GameState.selected_weapon)


func _on_join_room() -> void:
	var code := _join_edit.text.strip_edges().to_upper()
	if code == "":
		return
	Net.set_consent(true)
	Net.join_room(code)


func _on_save_name() -> void:
	ProfileStore.set_player_name(_auth_name_edit.text)
	_auth_name_edit.text = str(ProfileStore.profile["name"])
	if Net.is_connected_to_server():
		Net.send_message(AtlasProtocol.C_RENAME, {"name": str(ProfileStore.profile["name"])})
		_request_auth()


func _show_menu() -> void:
	_menu_box.visible = true
	_lobby_box.visible = false


func _show_lobby() -> void:
	_menu_box.visible = false
	_lobby_box.visible = true


func _on_message(type: String, payload: Dictionary) -> void:
	match type:
		AtlasProtocol.S_AUTH_OK:
			Net.is_authenticated = true
			GameState.auth_token = str(payload.get("token", ""))
			if payload.has("profile") and typeof(payload["profile"]) == TYPE_DICTIONARY:
				ProfileStore.apply_server_profile(payload["profile"])
				_auth_name_edit.text = str(ProfileStore.profile["name"])
			_on_authed()
		AtlasProtocol.S_QUEUE_STATE:
			var state := str(payload.get("state", ""))
			if state == "queued":
				_in_queue = true
				_queue_timer = 0.0
			elif state == "cancelled" or state == "matched":
				_in_queue = false
				if state == "cancelled":
					_status_label.text = "SEARCH CANCELLED"
		AtlasProtocol.S_ROOM_STATE:
			_in_queue = false
			_room = payload.get("room", {})
			GameState.current_room_id = str(_room.get("id", ""))
			_countdown = -1.0
			_render_lobby()
			_show_lobby()
		AtlasProtocol.S_ROOM_LEFT:
			_room = {}
			GameState.current_room_id = ""
			_show_menu()
			_status_label.text = "LEFT ROOM"
		AtlasProtocol.S_MATCH_START:
			_in_queue = false
			var match_info: Dictionary = payload.get("match", payload)
			GameState.current_room_id = str(match_info.get("room_id", _room.get("id", "")))
			match_started.emit(match_info)
		AtlasProtocol.S_MATCH_STATE:
			_check_countdown(payload)
		AtlasProtocol.S_ERROR:
			var code := str(payload.get("code", "error"))
			var msg := str(payload.get("message", ""))
			if code == "not_in_room":
				_room = {}
				_show_menu()
			_status_label.text = "ERROR: %s — %s" % [code.to_upper(), msg]
			_status_label.add_theme_color_override("font_color", UIStyle.RED)
			Sound.play_ui("ui_back")


func _check_countdown(payload: Dictionary) -> void:
	var state: Dictionary = payload.get("state", {})
	if state.has("starts_in_ms"):
		var ms := float(state["starts_in_ms"])
		if ms > 0.0:
			_countdown = ms / 1000.0


func _render_lobby() -> void:
	for c in _lobby_box.get_children():
		c.queue_free()
	_countdown_label = null
	var room_id := str(_room.get("id", ""))
	var code := str(_room.get("code", ""))
	var mode := str(_room.get("mode", "tdm"))
	var is_private := bool(_room.get("private", false))
	var players: Array = _room.get("players", [])
	var host_id := str(_room.get("host_id", ""))
	var my_id := str(ProfileStore.profile["player_id"])
	var match_state: Dictionary = _room.get("match", {})

	var head := UIStyle.panel(Color(UIStyle.WHITE.r, UIStyle.WHITE.g, UIStyle.WHITE.b, 0.12), 16)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_box.add_child(head)
	var hv := UIStyle.vbox(6)
	head.add_child(hv)
	hv.add_child(UIStyle.label("ROOM LOBBY", 13, UIStyle.MUTED))
	var code_row := UIStyle.hbox(10)
	var code_lbl := UIStyle.label(code if code != "" else room_id, 34, UIStyle.WHITE)
	code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(code_lbl)
	code_row.add_child(UIStyle.chip("PRIVATE" if is_private else "PUBLIC", UIStyle.AMBER if is_private else UIStyle.GREEN))
	hv.add_child(code_row)
	hv.add_child(UIStyle.label("%s  ·  %d / %d PLAYERS" % [str(mode).to_upper(), players.size(), int(_room.get("max_players", 8))], 13, UIStyle.MUTED))

	if not match_state.is_empty() and bool(match_state.get("running", false)):
		_countdown_label = UIStyle.label("STARTING…", 30, UIStyle.GREEN, HORIZONTAL_ALIGNMENT_CENTER)
		_lobby_box.add_child(_countdown_label)
		if match_state.has("starts_in_ms"):
			_countdown = maxf(0.0, float(match_state["starts_in_ms"]) / 1000.0)
	else:
		var hint := UIStyle.label("Share the room code. Every player must be READY and CONSENTED before the host can start.", 13, UIStyle.MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_lobby_box.add_child(hint)

	# RED team
	_lobby_box.add_child(_team_panel("RED TEAM", AtlasConstants.Team.RED, players, host_id, my_id))
	_lobby_box.add_child(_team_panel("BLUE TEAM", AtlasConstants.Team.BLUE, players, host_id, my_id))

	var consent_text := "CAMERA CONSENT: GIVEN" if _consent else "CAMERA CONSENT: NOT GIVEN — you cannot be targeted or score hits"
	var consent_btn := _btn(_lobby_box, "WITHDRAW CAMERA CONSENT" if _consent else "GIVE CAMERA CONSENT", UIStyle.AMBER, func():
		_consent = not _consent
		Net.set_consent(_consent)
		_render_lobby()
	)
	consent_btn.add_theme_font_size_override("font_size", 16)

	var my_ready := false
	var me_found := false
	for p in players:
		if str(p.get("id", "")) == my_id:
			me_found = true
			my_ready = bool(p.get("ready", false))
			_consent = bool(p.get("consent", _consent))
	if me_found:
		_ready_state = my_ready
		_btn(_lobby_box, "READY: YES" if _ready_state else "READY: NO", UIStyle.GREEN if _ready_state else UIStyle.MUTED, func():
			_ready_state = not _ready_state
			Net.set_ready(_ready_state, GameState.selected_weapon)
		)
	if host_id == my_id:
		var all_ready := true
		for p in players:
			if not bool(p.get("ready", false)) or not bool(p.get("consent", false)):
				all_ready = false
		var start_btn := _btn(_lobby_box, "START MATCH" if all_ready else "WAITING FOR READY + CONSENT", UIStyle.GREEN if all_ready else UIStyle.MUTED, func(): Net.start_match())
		start_btn.disabled = not all_ready
	_btn(_lobby_box, "LEAVE ROOM", UIStyle.RED, func():
		Net.leave_room()
		_room = {}
		_show_menu()
	)


func _team_panel(title: String, team: int, players: Array, host_id: String, my_id: String) -> PanelContainer:
	var col := AtlasConstants.team_color(team)
	var card := UIStyle.panel(Color(col.r, col.g, col.b, 0.45), 14)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UIStyle.vbox(6)
	card.add_child(v)
	v.add_child(UIStyle.label(title + "  ·  %d" % people_count(players, team), 14, col))
	for p in players:
		if int(p.get("team", -1)) != team:
			continue
		var row := UIStyle.hbox(8)
		var name_lbl := UIStyle.label(str(p.get("name", "PLAYER")), 17, UIStyle.WHITE)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)
		if str(p.get("id", "")) == host_id:
			row.add_child(UIStyle.chip("HOST", UIStyle.WHITE))
		if str(p.get("id", "")) == my_id:
			row.add_child(UIStyle.chip("YOU", UIStyle.BLUE))
		row.add_child(UIStyle.chip("READY", UIStyle.GREEN) if bool(p.get("ready", false)) else UIStyle.chip("NOT READY", UIStyle.DIM))
		row.add_child(UIStyle.chip("CONSENT", UIStyle.GREEN) if bool(p.get("consent", false)) else UIStyle.chip("NO CONSENT", UIStyle.RED))
		v.add_child(row)
	if people_count(players, team) == 0:
		v.add_child(UIStyle.label("— empty —", 13, UIStyle.DIM))
	return card


func people_count(players: Array, team: int) -> int:
	var n := 0
	for p in players:
		if int(p.get("team", -1)) == team:
			n += 1
	return n
