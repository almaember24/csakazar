class_name ARSession
extends Node3D
## ONLINE AR SESSION (Android ARCore / iOS ARKit).
## - Camera passthrough from the native plugin.
## - World tracking: camera follows the device pose.
## - AI vision: on-device person detection + pose, tracked and bound to
##   consenting registered participants (VisionService).
## - Server-authoritative combat: the client sends shot events, the server
##   validates fire rate, range and damage and broadcasts the results.
## The simulated backend never reaches this scene: online play requires real AR.

signal match_finished(results: Dictionary)
signal leave_requested(reason: String)

const POSITION_SEND_INTERVAL := 0.1
const CAMERA_BG_LAYER := -5

var match_info: Dictionary = {}
var mode: int = AtlasConstants.GameMode.TEAM_DEATHMATCH
var match_id: String = ""
var room_id: String = ""
var my_id: String = ""
var my_team: int = AtlasConstants.Team.RED

var _hud: HUD
var _camera: Camera3D
var _weapon_node: Node3D
var _weapon: WeaponController
var _effects: EffectPool
var _bg_layer: CanvasLayer
var _bg_rect: TextureRect
var _bg_fallback: ColorRect
var _markers: Dictionary = {}      # player_id -> Node3D marker
var _player_positions: Dictionary = {}  # player_id -> Vector3
var _player_states: Dictionary = {}     # player_id -> state dict from server
var _match_state: Dictionary = {}
var _server_players: Array = []
var _seq: int = 0
var _pending_shots: Dictionary = {}  # seq -> {time, target_id, weapon}
var _pos_timer: float = 0.0
var _yaw: float = 0.0
var _pitch: float = 0.0
var _recoil: float = 0.0
var _weapon_base: Vector3 = Vector3(0.26, -0.21, -0.42)
var _paused: bool = false
var _pause_menu: Control
var _finished: bool = false
var _last_tracking: int = -1
var _track_lost_time: float = 0.0
var _camera_ok: bool = false
var _started: bool = false
var _shots_hit: int = 0
var _hud_layer: CanvasLayer
var _compat_overlay: Control


func setup(info: Dictionary) -> void:
	match_info = info
	match_id = str(info.get("match_id", ""))
	room_id = str(info.get("room_id", ""))
	mode = AtlasConstants.mode_from_string(str(info.get("mode", "tdm")))
	_server_players = info.get("players", [])
	my_id = str(ProfileStore.profile["player_id"])
	my_team = AtlasConstants.Team.RED
	for p in _server_players:
		if str(p.get("id", "")) == my_id:
			my_team = int(p.get("team", AtlasConstants.Team.RED))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameState.current_match_id = match_id
	_weapon = WeaponController.new(GameState.selected_weapon)
	_effects = EffectPool.new()
	add_child(_effects)
	_build_camera()
	_build_background()
	_build_hud()
	_build_markers()
	Net.message_received.connect(_on_net_message)
	Net.disconnected_from_server.connect(_on_disconnected)
	PlatformAR.ar_error.connect(_on_ar_error)
	PlatformAR.tracking_state_changed.connect(_on_tracking_changed)

	# Start AR: initialize + camera. The lobby already collected consent.
	var result := PlatformAR.initialize_ar()
	if result != AtlasConstants.ARInitResult.OK:
		call_deferred("_fail_ar", result)
		return
	_camera_ok = PlatformAR.start_camera()
	if not _camera_ok:
		_hud.set_status("CAMERA UNAVAILABLE — RETRYING", UIStyle.RED)
	Net.send_message(AtlasProtocol.C_SET_WEAPON, {"weapon": _weapon.weapon_id})
	Net.set_consent(true)
	_refresh_weapon_model()
	Sound.start_ambient()
	Sound.play("match_start", -4.0)
	_hud.show_message("MATCH START", 1.5)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = 76.0
	_camera.near = 0.05
	_camera.far = 150.0
	_camera.current = true
	add_child(_camera)
	var anchor := Node3D.new()
	anchor.name = "WorldOrigin"
	add_child(anchor)


func _build_background() -> void:
	_bg_layer = CanvasLayer.new()
	_bg_layer.layer = CAMERA_BG_LAYER
	add_child(_bg_layer)
	_bg_fallback = ColorRect.new()
	_bg_fallback.color = Color(0.02, 0.022, 0.03)
	_bg_fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_layer.add_child(_bg_fallback)
	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.visible = false
	_bg_layer.add_child(_bg_rect)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 10
	add_child(_hud_layer)
	_hud = HUD.new()
	_hud_layer.add_child(_hud)
	_hud.fire_pressed.connect(_on_fire_pressed)
	_hud.reload_pressed.connect(_on_reload_pressed)
	_hud.pause_pressed.connect(_toggle_pause)


func _build_markers() -> void:
	for p in _server_players:
		var pid := str(p.get("id", ""))
		if pid == my_id or pid == "":
			continue
		var team := int(p.get("team", AtlasConstants.Team.RED))
		var col := AtlasConstants.team_color(team)
		var marker := Node3D.new()
		marker.name = "Marker_" + pid
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.35
		torus.outer_radius = 0.42
		torus.rings = 18
		torus.ring_segments = 6
		ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.5
		ring.material_override = mat
		ring.position = Vector3(0, 1.0, 0)
		marker.add_child(ring)
		var label := Label3D.new()
		label.text = str(p.get("name", "PLAYER"))
		label.font_size = 44
		label.pixel_size = 0.003
		label.position = Vector3(0, 2.05, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = col
		label.no_depth_test = true
		marker.add_child(label)
		marker.visible = false
		add_child(marker)
		_markers[pid] = marker
		_player_positions[pid] = Vector3.ZERO


func _refresh_weapon_model() -> void:
	if _weapon_node != null and is_instance_valid(_weapon_node):
		_weapon_node.queue_free()
	_weapon_node = WeaponModels.build(_weapon.weapon_id)
	_weapon_node.position = _weapon_base
	_weapon_node.rotation_degrees = Vector3(2.0, -3.0, 0.0)
	_camera.add_child(_weapon_node)


func _fail_ar(code: int) -> void:
	var reason := "AR_INIT_FAILED_%d" % code
	var message := "AR IS NOT AVAILABLE ON THIS DEVICE."
	if code == AtlasConstants.ARInitResult.PERMISSION_DENIED:
		reason = "camera_permission_denied"
		message = "CAMERA PERMISSION IS REQUIRED FOR AR MATCHES."
	elif code == AtlasConstants.ARInitResult.UNSUPPORTED_DEVICE:
		reason = "ar_unsupported"
		message = "THIS DEVICE DOES NOT SUPPORT AR. ONLINE MATCHES NEED AR FOR PLAYER TARGETING. USE PRACTICE MODE."
	_show_compat_overlay(message)
	leave_requested.emit(reason)


func _show_compat_overlay(message: String) -> void:
	if _compat_overlay != null:
		return
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	_compat_overlay = ColorRect.new()
	(_compat_overlay as ColorRect).color = Color(0, 0, 0, 0.9)
	_compat_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_compat_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_compat_overlay.add_child(center)
	var panel := UIStyle.panel(Color(UIStyle.AMBER.r, UIStyle.AMBER.g, UIStyle.AMBER.b, 0.6), 24)
	center.add_child(panel)
	var col := UIStyle.vbox(12)
	panel.add_child(col)
	col.add_child(UIStyle.label("AR COMPATIBILITY", 24, UIStyle.AMBER, HORIZONTAL_ALIGNMENT_CENTER))
	var l := UIStyle.label(message, 16, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(340, 0)
	col.add_child(l)
	var back := UIStyle.button("BACK TO MENU", UIStyle.WHITE)
	back.pressed.connect(func(): leave_requested.emit("user_left"))
	col.add_child(back)


func _on_ar_error(code: String) -> void:
	if code == "camera_permission_denied":
		_show_message_status("CAMERA PERMISSION DENIED", UIStyle.RED)
	elif code == "camera_failure" or code == "camera_start_failed":
		_show_message_status("CAMERA ERROR — TRY AGAIN", UIStyle.RED)


func _on_tracking_changed(state: int) -> void:
	match state:
		AtlasConstants.TrackingState.TRACKING:
			_hud.show_message("", 0.01)
		AtlasConstants.TrackingState.LIMITED:
			_hud.show_message("TRACKING LIMITED — MOVE SLOWLY AND KEEP TEXTURE IN VIEW", 2.0)
		_:
			_hud.show_message("TRACKING LOST — POINT THE CAMERA AT THE FLOOR OR A WALL", 2.0)


func _show_message_status(text: String, color: Color) -> void:
	if _hud != null:
		_hud.set_status(text, color)


func _on_disconnected(reason: String) -> void:
	if _finished:
		return
	_hud.show_message("CONNECTION LOST — RECONNECTING…", 2.5)
	Net.reconnecting.connect(func(attempt: int):
		if attempt > 0 and _hud != null:
			_hud.show_message("RECONNECTING (%d)…" % attempt, 1.5)
	, CONNECT_ONE_SHOT)


func _unhandled_input(event: InputEvent) -> void:
	if _paused or not _started:
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == 0:
			_apply_look(drag.relative)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_apply_look(mm.relative)
	elif event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		match key.keycode:
			KEY_F, KEY_SPACE:
				_on_fire_pressed()
			KEY_R:
				_on_reload_pressed()
			KEY_ESCAPE:
				_toggle_pause()


func _apply_look(relative: Vector2) -> void:
	# Free-look offset: rotates the weapon/camera view around the AR pose.
	var sens := 0.0025 * float(SettingsStore.get_value("look_sensitivity"))
	_yaw = clampf(_yaw - relative.x * sens, -0.9, 0.9)
	_pitch = clampf(_pitch - relative.y * sens, -0.5, 0.5)


func _process(delta: float) -> void:
	if _finished:
		return
	if _paused:
		return
	_weapon.tick(delta)
	_recoil = lerpf(_recoil, 0.0, clampf(delta * 12.0, 0.0, 1.0))

	# --- AR pose -> camera
	var pose := PlatformAR.get_device_pose()
	var tracking_now := PlatformAR.get_tracking_state()
	if bool(pose.get("valid", false)) and tracking_now == AtlasConstants.TrackingState.TRACKING:
		var rot: Variant = pose.get("rotation", Quaternion.IDENTITY)
		var pos: Variant = pose.get("position", Vector3.ZERO)
		var basis: Basis
		if typeof(rot) == TYPE_QUATERNION:
			basis = Basis(rot)
		else:
			basis = Basis.IDENTITY
		var free_look := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
		_camera.global_transform = Transform3D(basis * free_look, pos)
		_last_tracking = tracking_now
		_track_lost_time = 0.0
	else:
		_track_lost_time += delta
		_last_tracking = tracking_now

	# --- camera feed background
	var frame := PlatformAR.get_camera_frame()
	if bool(frame.get("available", false)) and frame.get("texture", null) != null:
		_bg_rect.texture = frame["texture"]
		_bg_rect.visible = true
	elif not _camera_ok and _track_lost_time > 3.0:
		_camera_ok = PlatformAR.start_camera()
	if not PlatformAR.is_real_ar():
		_show_message_status("NO REAL AR BACKEND", UIStyle.RED)

	# --- AI vision: run detection on the latest camera frame and bind participants
	if PlatformAR.camera_running and VisionService.is_available():
		VisionService.process_frame(frame)
		_bind_participants()

	# --- send my pose to the server at 10 Hz
	_pos_timer += delta
	if _pos_timer >= POSITION_SEND_INTERVAL:
		_pos_timer = 0.0
		var my_pos: Vector3 = _camera.global_position if _camera != null else Vector3.ZERO
		Net.send_position(my_pos, _camera.global_rotation.y if _camera != null else 0.0, _camera.global_rotation.x if _camera != null else 0.0, tracking_now == AtlasConstants.TrackingState.TRACKING)

	# --- update markers from server positions (interpolated)
	for pid in _markers.keys():
		var marker: Node3D = _markers[pid]
		if not _player_positions.has(pid):
			continue
		var pos: Vector3 = _player_positions[pid]
		marker.visible = pos != Vector3.ZERO
		if marker.visible:
			marker.global_position = marker.global_position.lerp(pos, clampf(delta * 6.0, 0.0, 1.0)) if marker.global_position.distance_to(pos) < 8.0 else pos

	_update_hud()


func _bind_participants() -> void:
	for p in _server_players:
		var pid := str(p.get("id", ""))
		if pid == my_id:
			continue
		var st: Dictionary = _player_states.get(pid, {})
		if st.is_empty():
			continue
		var consented := bool(st.get("consent", p.get("consent", false)))
		var active := bool(st.get("connected", true)) and (int(st.get("team", -1)) != my_team or mode == AtlasConstants.GameMode.FREE_FOR_ALL) and bool(st.get("alive", true))
		if not consented or not active:
			VisionService.participant_left(pid)
			continue
		# Rebind if not bound or track died.
		var bound_id := -1
		for t in VisionService.tracker.get_tracks():
			if str(t.get("player_id", "")) == pid and int(t.get("state", 0)) == AtlasConstants.TargetState.ACTIVE_CONSENTED:
				bound_id = int(t["track_id"])
				break
		if bound_id == -1:
			VisionService.bind_participant(pid, str(p.get("name", "PLAYER")), int(p.get("team", AtlasConstants.Team.RED)), consented, active)


func _get_camera_forward() -> Vector3:
	return -_camera.global_transform.basis.z.normalized()


func _on_fire_pressed() -> void:
	if _paused or _finished or not _started:
		return
	if not _weapon.try_fire(true):
		if _weapon.ammo <= 0 and not _weapon.reloading:
			Sound.play("dry_fire", -8.0)
			_start_reload()
		return
	_fire_shot()


func _start_reload() -> void:
	if _weapon.start_reload():
		Sound.play_reload(_weapon.weapon_id)
		Net.send_reload()


func _on_reload_pressed() -> void:
	if _paused or _finished:
		return
	_start_reload()


func _fire_shot() -> void:
	var weapon := _weapon.weapon
	var color: Color = weapon["color"]
	Sound.play_weapon(_weapon.weapon_id)
	_recoil = 1.0
	if bool(SettingsStore.get_value("haptics")):
		Input.vibrate_handheld(18)
	var origin := _camera.global_position
	var forward := _get_camera_forward()
	var muzzle := origin + forward * 0.45
	if _weapon_node != null and _weapon_node.has_node("Muzzle"):
		muzzle = (_weapon_node.get_node("Muzzle") as Node3D).global_position
	_effects.spawn_flash(_camera, Color(1.0, 0.85, 0.6), Vector3(0.26, -0.2, -0.8))

	var targets := VisionService.get_active_targets()
	var hit_info := {"hit": false}
	var target: Dictionary = {}
	for t in targets:
		var res := TargetPolicy.hit_test(Vector2(0.5, 0.5), t)
		if bool(res["hit"]):
			hit_info = res
			target = t
			break
	_seq += 1
	var end_point := origin + forward * float(weapon["max_range"])
	var target_id := ""
	var target_pos := end_point
	var part_name := ""
	var hit_flag := false
	if not target.is_empty():
		target_id = str(target.get("player_id", ""))
		part_name = str(hit_info.get("part_name", ""))
		hit_flag = true
		if _player_positions.has(target_id) and _player_positions[target_id] != Vector3.ZERO:
			target_pos = _player_positions[target_id] + Vector3(0, 1.2, 0)
			end_point = target_pos
		else:
			target_pos = origin + forward * 8.0
			end_point = target_pos
	_pending_shots[_seq] = {"time": Time.get_ticks_msec(), "target_id": target_id, "weapon": _weapon.weapon_id, "hit": hit_flag}
	# Send the shot. The server validates and answers with shot_result.
	Net.send_fire(_seq, _weapon.weapon_id, target_id, origin, target_pos, Vector2(0.5, 0.5), part_name, hit_flag)
	_effects.spawn_beam(muzzle, end_point, color, float(weapon["beam_width"]), 0.09)
	if hit_flag:
		_effects.spawn_impact(end_point, color, 0.4)
		_shots_hit += 1
	_update_hud()


func _on_net_message(type: String, payload: Dictionary) -> void:
	if _finished:
		return
	match type:
		AtlasProtocol.S_MATCH_STATE:
			_apply_match_state(payload)
		AtlasProtocol.S_SHOT_RESULT:
			_apply_shot_result(payload)
		AtlasProtocol.S_MATCH_EVENT:
			_apply_match_event(payload)
		AtlasProtocol.S_DAMAGE:
			_apply_damage(payload)
		AtlasProtocol.S_MATCH_END:
			_apply_match_end(payload)
		AtlasProtocol.S_ERROR:
			var code := str(payload.get("code", ""))
			if code == "not_in_match":
				_show_message_status("NOT IN MATCH", UIStyle.RED)


func _apply_match_state(payload: Dictionary) -> void:
	if payload.has("match_id") and str(payload["match_id"]) != match_id and str(payload["match_id"]) != "":
		return
	var state: Dictionary = payload.get("state", payload)
	_match_state = state
	if not _started and bool(state.get("running", false)):
		_started = true
	var players: Dictionary = state.get("players", {})
	for pid in players.keys():
		var p: Dictionary = players[pid]
		_player_states[pid] = p
		var arr: Variant = p.get("pos", [0, 0, 0])
		if typeof(arr) == TYPE_ARRAY and arr.size() >= 3:
			var pos := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
			# Only trust positions of other players (server echoes ours too).
			if pid != my_id:
				_player_positions[pid] = pos


func _apply_shot_result(payload: Dictionary) -> void:
	var seq := int(payload.get("seq", -1))
	if _pending_shots.has(seq):
		_pending_shots.erase(seq)
	var hit := bool(payload.get("hit", false))
	var killed := bool(payload.get("killed", false))
	var reason := str(payload.get("reason", ""))
	if hit:
		_hud.show_hitmarker(killed)
		if killed:
			Sound.play("elimination", -3.0)
		elif float(payload.get("shield_damage", 0.0)) > 0.0:
			Sound.play("shield_hit", -4.0)
		else:
			Sound.play("hit", -4.0)
	elif reason != "":
		if reason == "cooldown":
			_hud.add_feed("SHOT REJECTED: COOLDOWN", UIStyle.AMBER)
		elif reason == "target_not_valid":
			_hud.add_feed("TARGET NOT CONSENTED", UIStyle.AMBER)


func _apply_match_event(payload: Dictionary) -> void:
	var ev: Dictionary = payload.get("event", payload)
	var etype := str(ev.get("type", ""))
	match etype:
		"kill":
			var attacker := str(ev.get("attacker_name", "PLAYER"))
			var victim := str(ev.get("victim_name", "PLAYER"))
			_hud.add_feed("%s  ▸  %s" % [attacker, victim], UIStyle.WHITE)
		"respawn":
			pass
		"zone_capture":
			_hud.add_feed("ZONE CAPTURED BY %s" % str(ev.get("team_name", "")), UIStyle.GREEN)
		"match_started":
			_hud.show_message("GO!", 1.0)


func _apply_damage(payload: Dictionary) -> void:
	_hud.show_damage_flash()
	var shield_absorbed := float(payload.get("shield_absorbed", 0.0))
	Sound.play("shield_hit" if shield_absorbed > 0.0 else "hit", -5.0)
	if bool(payload.get("killed", false)):
		_hud.show_message("ELIMINATED — RESPAWNING…", 2.2)
		Sound.play("elimination", 0.0)
		if bool(SettingsStore.get_value("haptics")):
			Input.vibrate_handheld(110)
	elif bool(SettingsStore.get_value("haptics")):
		Input.vibrate_handheld(30)


func _apply_match_end(payload: Dictionary) -> void:
	if _finished:
		return
	_finished = true
	var results: Dictionary = payload.get("results", payload)
	var players_map: Dictionary = results.get("players", {})
	var players_list: Array = []
	if typeof(players_map) == TYPE_DICTIONARY:
		for pid in players_map.keys():
			players_list.append(players_map[pid])
	elif typeof(players_map) == TYPE_ARRAY:
		players_list = players_map.values()
	var me: Dictionary = {}
	for p in players_list:
		if str(p.get("id", "")) == my_id:
			me = p
	var winner := int(results.get("winner_team", AtlasConstants.Team.NONE))
	var win := false
	if mode == AtlasConstants.GameMode.FREE_FOR_ALL:
		var best_kills := -1
		var best_id := ""
		for p in players_list:
			if int(p.get("kills", 0)) > best_kills:
				best_kills = int(p.get("kills", 0))
				best_id = str(p.get("id", ""))
		win = best_id == my_id
	else:
		win = winner == my_team
	var summary := {
		"mode": AtlasConstants.mode_to_string(mode),
		"online": true,
		"win": win,
		"winner_team": winner,
		"team_scores": results.get("team_scores", {"red": 0, "blue": 0}),
		"kills": int(me.get("kills", 0)),
		"deaths": int(me.get("deaths", 0)),
		"assists": int(me.get("assists", 0)),
		"score": int(me.get("score", 0)),
		"best_streak": int(me.get("best_streak", 0)),
		"accuracy": float(_shots_hit) / maxf(1.0, float(_weapon.shots_fired)),
		"duration": float(results.get("duration", 0.0)),
		"players": players_list,
	}
	_cleanup_ar()
	Sound.play("match_end", -2.0)
	match_finished.emit(summary)


func _update_hud() -> void:
	if _hud == null:
		return
	var me_state: Dictionary = _player_states.get(my_id, {})
	var health := float(me_state.get("health", 100.0))
	var shield := float(me_state.get("shield", 50.0))
	_hud.set_vitals(health, shield)
	_hud.set_weapon(_weapon.weapon_id, _weapon.ammo, _weapon.magazine, _weapon.reloading, _weapon.reload_left)
	var ts: Dictionary = _match_state.get("team_scores", {})
	_hud.set_scores(int(ts.get("red", 0)), int(ts.get("blue", 0)), mode)
	if mode == AtlasConstants.GameMode.FREE_FOR_ALL:
		_hud.set_scores(int(me_state.get("kills", 0)), int(me_state.get("deaths", 0)), mode)
	var time_left := float(_match_state.get("time_left", 0.0))
	if time_left > 0.0:
		var s := int(ceil(time_left))
		_hud.set_timer("%02d:%02d" % [s / 60, s % 60])
	else:
		_hud.set_timer("LIVE" if _started else "WAIT")
	_hud.set_status("AR %s · %s · CONNECTED" % [PlatformAR.tracking_state_name(), String.num(Net.latency_ms) + "ms" if Net.latency_ms >= 0 else "--"], UIStyle.GREEN if PlatformAR.is_tracking() else UIStyle.AMBER)

	# Indicators: AI active targets (registered + consented) and server players.
	var vp_size := get_viewport().get_visible_rect().size
	var indicators: Array = []
	for t in VisionService.get_active_targets():
		var bbox: Rect2 = t.get("bbox", Rect2())
		var norm_center: Vector2 = bbox.get_center()
		var screen := Vector2(norm_center.x * vp_size.x, norm_center.y * vp_size.y)
		var team := int(t.get("team", AtlasConstants.Team.NONE))
		indicators.append({
			"pos": screen,
			"label": str(t.get("player_name", "PLAYER")),
			"color": AtlasConstants.team_color(team),
			"health": float(t.get("confidence_factor", 1.0)),
			"target": true,
		})
	for pid in _markers.keys():
		var st: Dictionary = _player_states.get(pid, {})
		if st.is_empty() or not bool(st.get("consent", false)):
			continue
		var marker: Node3D = _markers[pid]
		if not marker.visible or _camera.is_position_behind(marker.global_position):
			continue
		var screen_pos := _camera.unproject_position(marker.global_position + Vector3(0, 1.0, 0))
		if screen_pos.x < -80 or screen_pos.y < -80 or screen_pos.x > vp_size.x + 80 or screen_pos.y > vp_size.y + 80:
			continue
		indicators.append({
			"pos": screen_pos,
			"label": str(st.get("name", "PLAYER")),
			"color": AtlasConstants.team_color(int(st.get("team", AtlasConstants.Team.NONE))),
			"health": float(st.get("health", 100.0)) / 100.0,
			"target": bool(st.get("alive", true)) and bool(st.get("consented", false)),
		})
	_hud.set_indicators(indicators)


func _toggle_pause() -> void:
	if _paused:
		_resume()
	else:
		_pause()


func _pause() -> void:
	_paused = true
	if _pause_menu == null:
		_build_pause_menu()
	_pause_menu.visible = true
	Sound.play_ui("ui_click")


func _resume() -> void:
	_paused = false
	if _pause_menu != null:
		_pause_menu.visible = false
	Sound.play_ui("ui_back")


func _build_pause_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_pause_menu = ColorRect.new()
	(_pause_menu as ColorRect).color = Color(0, 0, 0, 0.75)
	_pause_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_pause_menu)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_menu.add_child(center)
	var panel := UIStyle.panel(Color(1, 1, 1, 0.12), 26)
	center.add_child(panel)
	var col := UIStyle.vbox(12)
	col.custom_minimum_size = Vector2(340, 0)
	panel.add_child(col)
	col.add_child(UIStyle.label("PAUSED", 30, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
	var note := UIStyle.label("Camera processing is paused. The match keeps running on the server.", 13, UIStyle.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(300, 0)
	col.add_child(note)
	var resume := UIStyle.button("RESUME", UIStyle.GREEN)
	resume.pressed.connect(_resume)
	col.add_child(resume)
	var consent_off := UIStyle.button("WITHDRAW CAMERA CONSENT & LEAVE", UIStyle.AMBER, 52)
	consent_off.add_theme_font_size_override("font_size", 15)
	consent_off.pressed.connect(func():
		Net.set_consent(false)
		_leave("consent_withdrawn")
	)
	col.add_child(consent_off)
	var leave := UIStyle.button("LEAVE MATCH", UIStyle.RED)
	leave.pressed.connect(func(): _leave("user_left"))
	col.add_child(leave)


func _leave(reason: String) -> void:
	_finished = true
	_cleanup_ar()
	Net.leave_room()
	leave_requested.emit(reason)


func _cleanup_ar() -> void:
	PlatformAR.stop_camera()
	_bg_rect.visible = false
	Sound.stop_ambient()


func _exit_tree() -> void:
	if Net.message_received.is_connected(_on_net_message):
		Net.message_received.disconnect(_on_net_message)
	if Net.disconnected_from_server.is_connected(_on_disconnected):
		Net.disconnected_from_server.disconnect(_on_disconnected)
	Sound.stop_ambient()
