extends Node
## WebSocket multiplayer client. Autoload: Net.
## Handles connect, guest auth, message routing, latency measurement and
## automatic reconnection with session resume.

signal connected_to_server
signal disconnected_from_server(reason: String)
signal message_received(type: String, payload: Dictionary)
signal connection_failed(reason: String)
signal latency_updated(ms: int)
signal reconnecting(attempt: int)

enum State { DISCONNECTED, CONNECTING, CONNECTED, RECONNECTING }

const CONNECT_TIMEOUT := 8.0
const MAX_RECONNECT_ATTEMPTS := 6
const PING_INTERVAL := 2.0

var state: int = State.DISCONNECTED
var url: String = ""
var latency_ms: int = -1
var is_authenticated: bool = false
var server_time_offset_ms: float = 0.0
var last_error: String = ""
var total_messages_sent: int = 0
var total_messages_received: int = 0

var _ws: WebSocketPeer = null
var _connect_timer: float = 0.0
var _ping_timer: float = 0.0
var _reconnect_attempts: int = 0
var _reconnect_delay: float = 0.0
var _want_connection: bool = false
var _resume_room: String = ""
var _outbox: Array = []
var _rtt_probe_sent_at: Dictionary = {}
var _probe_seq: int = 0
var _tokens: Dictionary = {}  # server url -> guest token


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func resolve_url(custom_url: String = "") -> String:
	if custom_url != "":
		return custom_url
	var setting := str(SettingsStore.get_value("server_url"))
	if setting != "":
		return setting
	return AtlasConstants.DEFAULT_SERVER_URL


func connect_to_server(custom_url: String = "") -> void:
	if url != "":
		_tokens[url] = GameState.auth_token
	url = resolve_url(custom_url)
	GameState.auth_token = str(_tokens.get(url, GameState.auth_token if _tokens.is_empty() else ""))
	if url == "":
		connection_failed.emit("no_server_url")
		return
	last_error = ""
	_want_connection = true
	_reconnect_attempts = 0
	_open_socket()


func _open_socket() -> void:
	if _ws != null:
		_ws.close()
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 256 * 1024
	_ws.outbound_buffer_size = 1024 * 1024
	var err := _ws.connect_to_url(url)
	if err != OK:
		last_error = "connect_error_%d" % err
		connection_failed.emit(last_error)
		state = State.DISCONNECTED
		return
	state = State.CONNECTING
	_connect_timer = 0.0


func disconnect_from_server() -> void:
	_want_connection = false
	_resume_room = ""
	is_authenticated = false
	state = State.DISCONNECTED
	if _ws != null:
		_ws.close()
		_ws = null
	disconnected_from_server.emit("client_disconnect")


func is_connected_to_server() -> bool:
	return state == State.CONNECTED and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func send_message(type: String, payload: Dictionary = {}) -> bool:
	if not is_connected_to_server():
		return false
	if _ws.put_packet(AtlasProtocol.encode(type, payload).to_utf8_buffer()) != OK:
		return false
	total_messages_sent += 1
	return true


func _process(delta: float) -> void:
	if _ws != null:
		_ws.poll()
		var ready := _ws.get_ready_state()
		match ready:
			WebSocketPeer.STATE_OPEN:
				if state == State.CONNECTING or state == State.RECONNECTING:
					_on_open()
				_drain_packets()
				_tick_ping(delta)
			WebSocketPeer.STATE_CONNECTING:
				_connect_timer += delta
				if _connect_timer > CONNECT_TIMEOUT:
					last_error = "connect_timeout"
					_ws.close()
					_ws = null
					_handle_drop("connect_timeout")
			WebSocketPeer.STATE_CLOSED:
				var code := _ws.get_close_code()
				_ws = null
				_handle_drop("closed_%d" % code)
	if state == State.RECONNECTING and _want_connection and _ws == null:
		_reconnect_delay -= delta
		if _reconnect_delay <= 0.0:
			_open_socket()


func _on_open() -> void:
	state = State.CONNECTED
	_connect_timer = 0.0
	_ping_timer = 0.0
	reconnecting.emit(0)
	if _resume_room == "" and GameState.auth_token == "":
		connected_to_server.emit()
	else:
		# Authenticate first when a token exists. The UI's connected callback
		# requests first-time guest auth only when no token is available.
		send_message(AtlasProtocol.C_AUTH_GUEST, {
			"player_id": ProfileStore.profile["player_id"],
			"name": ProfileStore.profile["name"],
			"token": GameState.auth_token,
			"protocol": AtlasProtocol.VERSION,
		})


func _handle_drop(reason: String) -> void:
	var was_connected := state == State.CONNECTED
	if _want_connection and _reconnect_attempts < MAX_RECONNECT_ATTEMPTS:
		_reconnect_attempts += 1
		_reconnect_delay = minf(8.0, 0.5 * pow(2.0, _reconnect_attempts - 1))
		state = State.RECONNECTING
		reconnecting.emit(_reconnect_attempts)
		if was_connected:
			disconnected_from_server.emit(reason)
		return
	state = State.DISCONNECTED
	last_error = reason
	is_authenticated = false
	if was_connected or not _want_connection:
		disconnected_from_server.emit(reason)


func _drain_packets() -> void:
	while _ws != null and _ws.get_available_packet_count() > 0:
		var raw := _ws.get_packet().get_string_from_utf8()
		total_messages_received += 1
		var msg := AtlasProtocol.decode(raw)
		if not bool(msg["valid"]):
			continue
		var type: String = msg["t"]
		var payload: Dictionary = msg["d"]
		if type == AtlasProtocol.S_PONG:
			var seq := int(payload.get("seq", -1))
			if _rtt_probe_sent_at.has(seq):
				var sent_ms := float(_rtt_probe_sent_at[seq])
				latency_ms = int(Time.get_ticks_msec() - sent_ms)
				_rtt_probe_sent_at.erase(seq)
				latency_updated.emit(latency_ms)
			if payload.has("server_time"):
				server_time_offset_ms = float(payload["server_time"]) - float(Time.get_unix_time_from_system() * 1000.0)
		elif type == AtlasProtocol.S_AUTH_OK:
			is_authenticated = true
			GameState.auth_token = str(payload.get("token", GameState.auth_token))
			if payload.has("profile") and typeof(payload["profile"]) == TYPE_DICTIONARY:
				ProfileStore.apply_server_profile(payload["profile"])
			if _resume_room != "":
				send_message(AtlasProtocol.C_JOIN_ROOM, {"room_id": _resume_room})
		elif type == AtlasProtocol.S_ROOM_STATE:
			var room: Dictionary = payload.get("room", {})
			GameState.current_room_id = str(room.get("id", ""))
			_resume_room = GameState.current_room_id
		elif type == AtlasProtocol.S_ROOM_LEFT:
			_resume_room = ""
			GameState.current_room_id = ""
		message_received.emit(type, payload)


func _tick_ping(delta: float) -> void:
	_ping_timer += delta
	if _ping_timer >= PING_INTERVAL:
		_ping_timer = 0.0
		_probe_seq += 1
		_rtt_probe_sent_at[_probe_seq] = Time.get_ticks_msec()
		send_message(AtlasProtocol.C_PING, {"seq": _probe_seq, "client_time": Time.get_unix_time_from_system() * 1000.0})
	# Drop stale probes
	for seq in _rtt_probe_sent_at.keys():
		if Time.get_ticks_msec() - float(_rtt_probe_sent_at[seq]) > 10000:
			_rtt_probe_sent_at.erase(seq)


## High level helpers -------------------------------------------------------

func authenticate_guest() -> bool:
	return send_message(AtlasProtocol.C_AUTH_GUEST, {
		"player_id": ProfileStore.profile["player_id"],
		"name": ProfileStore.profile["name"],
		"token": GameState.auth_token,
		"protocol": AtlasProtocol.VERSION,
	})


func quick_match(mode: int, weapon_id: String) -> bool:
	return send_message(AtlasProtocol.C_QUICK_MATCH, {"mode": AtlasConstants.mode_to_string(mode), "weapon": weapon_id})


func create_room(mode: int, is_private: bool, max_players: int = 8, weapon_id: String = "rifle") -> bool:
	return send_message(AtlasProtocol.C_CREATE_ROOM, {
		"mode": AtlasConstants.mode_to_string(mode),
		"private": is_private,
		"max_players": max_players,
		"weapon": weapon_id,
	})


func join_room(room_id_or_code: String) -> bool:
	return send_message(AtlasProtocol.C_JOIN_ROOM, {"room_id": room_id_or_code, "code": room_id_or_code})


func leave_room() -> bool:
	return send_message(AtlasProtocol.C_LEAVE_ROOM, {})


func set_consent(consented: bool) -> bool:
	return send_message(AtlasProtocol.C_SET_CONSENT, {"consented": consented})


func set_ready(ready: bool, weapon_id: String) -> bool:
	return send_message(AtlasProtocol.C_SET_READY, {"ready": ready, "weapon": weapon_id})


func set_weapon(weapon_id: String) -> bool:
	return send_message(AtlasProtocol.C_SET_WEAPON, {"weapon": weapon_id})


func send_position(pos: Vector3, yaw: float, pitch: float, tracking: bool = true) -> bool:
	return send_message(AtlasProtocol.C_POSITION, {
		"p": AtlasProtocol.vec3_to_array(pos),
		"yaw": snappedf(yaw, 0.01),
		"pitch": snappedf(pitch, 0.01),
		"tracking": tracking,
		"t": Time.get_ticks_msec(),
	})


func send_fire(seq: int, weapon_id: String, target_player_id: String, origin: Vector3, target_pos: Vector3, aim_normalized: Vector2, body_part: String, hit: bool) -> bool:
	return send_message(AtlasProtocol.C_FIRE, {
		"seq": seq,
		"weapon": weapon_id,
		"target_id": target_player_id,
		"origin": AtlasProtocol.vec3_to_array(origin),
		"target_pos": AtlasProtocol.vec3_to_array(target_pos),
		"aim": [snappedf(aim_normalized.x, 0.001), snappedf(aim_normalized.y, 0.001)],
		"body_part": body_part,
		"hit": hit,
		"client_time": Time.get_unix_time_from_system() * 1000.0,
	})


func send_reload() -> bool:
	return send_message(AtlasProtocol.C_RELOAD, {})


func request_profile() -> bool:
	return send_message(AtlasProtocol.C_GET_PROFILE, {})


func request_leaderboard(limit: int = 20) -> bool:
	return send_message(AtlasProtocol.C_GET_LEADERBOARD, {"limit": limit})


func cancel_queue() -> bool:
	return send_message(AtlasProtocol.C_CANCEL_QUEUE, {})


func start_match() -> bool:
	return send_message(AtlasProtocol.C_START_MATCH, {})
