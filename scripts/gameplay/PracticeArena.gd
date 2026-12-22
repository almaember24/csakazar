class_name PracticeArena
extends Node3D
## PRACTICE RANGE — non-AR practice mode.
## A 3D laser range with six registered practice participants (combat robots).
## This is NOT augmented reality. It uses the same combat, weapon, HUD and
## rule code as real online matches so the player can train and warm up.

signal exit_requested(summary: Dictionary)

const BOT_COUNT := 6
const LOOK_SENSITIVITY := 0.0032
const PITCH_LIMIT := 1.15
const AIM_ASSIST_DEGREES := 3.5

var _camera: Camera3D
var _player_root: Node3D
var _yaw: float = 0.0
var _pitch: float = 0.0
var _weapon_node: Node3D
var _weapon: WeaponController
var _effects: EffectPool
var _hud: HUD
var _pause_menu: Control
var _rules: MatchRules
var _player_health: HealthSystem = HealthSystem.new()
var _bots: Array = []
var _player_respawn_left: float = 0.0
var _aim_assist_enabled: bool = true
var _paused: bool = false
var _drag_active: bool = false
var _paused_time: float = 0.0
var _recoil: float = 0.0
var _kick: float = 0.0
var _weapon_base_pos: Vector3 = Vector3(0.26, -0.21, -0.42)
var _elapsed: float = 0.0
var _shots_hit: int = 0
var _target_scan_timer: float = 0.0
var _locked_bot_id: String = ""
var _locked_distance: float = 0.0
var _ar_enabled: bool = false
var _ar_bg_layer: CanvasLayer
var _ar_bg_rect: TextureRect
var _ar_anchor_transform: Transform3D = Transform3D.IDENTITY
var _ar_pose_lost_time: float = 0.0
var _ar_anchors_ready: bool = false


func _ready() -> void:
	_build_world()
	_build_player()
	_initialize_ar_practice()
	_effects = EffectPool.new()
	add_child(_effects)
	_rules = MatchRules.new(AtlasConstants.GameMode.PRACTICE)
	_rules.running = true
	_rules.add_player("player", str(ProfileStore.profile["name"]), AtlasConstants.Team.RED)
	_spawn_bots()
	_build_hud()
	Sound.start_ambient()
	Sound.play("match_start", -4.0)
	_hud.show_message("PRACTICE RANGE  ·  AIM WITH SWIPE · FIRE TO ENGAGE", 3.0)
	_refresh_weapon_model()
	_update_hud()


func _initialize_ar_practice() -> void:
	## Real camera passthrough is enabled only when the native ARCore/ARKit
	## plugin initializes successfully. Desktop and unsupported devices keep
	## the clearly labelled simulated range.
	if not PlatformAR.is_real_ar():
		return
	var result := PlatformAR.initialize_ar()
	if result != AtlasConstants.ARInitResult.OK or not PlatformAR.start_camera():
		return
	_ar_enabled = true
	_ar_bg_layer = CanvasLayer.new()
	_ar_bg_layer.layer = -5
	_ar_bg_layer.name = "ARCameraBackground"
	add_child(_ar_bg_layer)
	_ar_bg_rect = TextureRect.new()
	_ar_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ar_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ar_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_ar_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ar_bg_rect.visible = false
	_ar_bg_layer.add_child(_ar_bg_rect)
	var pose := PlatformAR.get_device_pose()
	if bool(pose.get("valid", false)):
		var rotation: Variant = pose.get("rotation", Quaternion.IDENTITY)
		var basis := Basis(rotation) if typeof(rotation) == TYPE_QUATERNION else Basis.IDENTITY
		_ar_anchor_transform = Transform3D(basis, pose.get("position", Vector3.ZERO))
		_ar_anchors_ready = true
		_player_root.global_transform = _ar_anchor_transform


func _update_ar_camera() -> void:
	if not _ar_enabled:
		return
	var frame := PlatformAR.get_camera_frame()
	if bool(frame.get("available", false)) and frame.get("texture", null) != null:
		_ar_bg_rect.texture = frame["texture"]
		_ar_bg_rect.visible = true
	var tracking := PlatformAR.get_tracking_state()
	var pose := PlatformAR.get_device_pose()
	if tracking == AtlasConstants.TrackingState.TRACKING and bool(pose.get("valid", false)):
		var rotation: Variant = pose.get("rotation", Quaternion.IDENTITY)
		var basis := Basis(rotation) if typeof(rotation) == TYPE_QUATERNION else Basis.IDENTITY
		var position: Vector3 = pose.get("position", Vector3.ZERO)
		var live_transform := Transform3D(basis, position)
		if not _ar_anchors_ready:
			_ar_anchor_transform = live_transform
			_ar_anchors_ready = true
			var offsets := [
				Vector3(-7.0, 0, -9.0), Vector3(-2.5, 0, -13.0), Vector3(2.5, 0, -10.5),
				Vector3(7.5, 0, -14.0), Vector3(-10.0, 0, -17.0), Vector3(4.0, 0, -19.0),
			]
			for i in range(mini(_bots.size(), offsets.size())):
				_bots[i].global_position = _ar_anchor_transform * offsets[i]
		_player_root.global_transform = live_transform
		_ar_pose_lost_time = 0.0
	else:
		_ar_pose_lost_time += get_process_delta_time()


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.009, 0.014)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.38, 0.48)
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.055, 0.075)
	env.fog_density = 0.018
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 28, 0)
	sun.light_energy = 0.85
	sun.light_color = Color(0.82, 0.88, 1.0)
	sun.shadow_enabled = true
	add_child(sun)

	# Floor with grid shader
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(90, 90)
	floor_mesh.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/materials/grid_floor.gdshader")
	floor_mesh.material_override = mat
	floor_mesh.position = Vector3(0, 0, -12)
	add_child(floor_mesh)

	# Boundary pylons in team colors
	for i in range(9):
		var x := -20.0 + float(i) * 5.0
		_pylon(Vector3(x, 0, -34), AtlasConstants.TEAM_COLORS[AtlasConstants.Team.BLUE], 3.2)
		_pylon(Vector3(x * 0.9, 0, 8), AtlasConstants.TEAM_COLORS[AtlasConstants.Team.RED], 1.8)
	for side in [-1.0, 1.0]:
		for j in range(6):
			_pylon(Vector3(21.0 * side, 0, -4.0 - float(j) * 6.0), Color(0.5, 0.55, 0.7), 2.2)

	# Distant skyline blocks for depth.
	for i in range(14):
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		var h := randf_range(6.0, 22.0)
		box.size = Vector3(randf_range(3.0, 7.0), h, randf_range(3.0, 6.0))
		mi.mesh = box
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.025, 0.028, 0.04)
		m.metallic = 0.4
		m.roughness = 0.6
		mi.material_override = m
		mi.position = Vector3(randf_range(-38.0, 38.0), h * 0.5, -40.0 - randf_range(0.0, 14.0))
		add_child(mi)


func _pylon(pos: Vector3, color: Color, height: float) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.22, height, 0.22)
	mi.mesh = box
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.07, 0.075, 0.09)
	m.metallic = 0.8
	m.roughness = 0.35
	mi.material_override = m
	mi.position = pos + Vector3(0, height * 0.5, 0)
	add_child(mi)
	var strip := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.09, height * 0.8, 0.26)
	strip.mesh = sbox
	var sm := StandardMaterial3D.new()
	sm.albedo_color = color
	sm.emission_enabled = true
	sm.emission = color
	sm.emission_energy_multiplier = 2.4
	strip.material_override = sm
	strip.position = pos + Vector3(0, height * 0.5, 0)
	add_child(strip)


func _build_player() -> void:
	_player_root = Node3D.new()
	_player_root.name = "PlayerRoot"
	_player_root.position = Vector3(0, 1.6, 0)
	add_child(_player_root)
	_camera = Camera3D.new()
	_camera.fov = 76.0
	_camera.near = 0.05
	_camera.far = 140.0
	_camera.current = true
	_player_root.add_child(_camera)
	_weapon = WeaponController.new(GameState.selected_weapon)
	_player_health.reset()


func _spawn_bots() -> void:
	var spots := [
		Vector3(-7.0, 0, -9.0), Vector3(-2.5, 0, -13.0), Vector3(2.5, 0, -10.5),
		Vector3(7.5, 0, -14.0), Vector3(-10.0, 0, -17.0), Vector3(4.0, 0, -19.0),
	]
	for i in range(BOT_COUNT):
		var bot := PracticeBot.new()
		var team := AtlasConstants.Team.BLUE if i % 2 == 0 else AtlasConstants.Team.RED
		# Bots on the player's team are marked as such; only opponents fire at the
		# player, and all registered bots can be hit in practice (friendly fire on).
		bot.setup("bot_%d" % i, PracticeBot.BOT_NAMES[i % PracticeBot.BOT_NAMES.size()], team, spots[i], 1.0 + 0.15 * float(i))
		bot.died.connect(_on_bot_died)
		bot.bot_fired.connect(_on_bot_fired)
		add_child(bot)
		if _ar_enabled:
			bot.global_position = _ar_anchor_transform * spots[i]
		_bots.append(bot)
		_rules.add_player(bot.bot_id, bot.player_name, team)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	layer.name = "HudLayer"
	add_child(layer)
	_hud = HUD.new()
	layer.add_child(_hud)
	_hud.fire_pressed.connect(_on_fire_pressed)
	_hud.reload_pressed.connect(_on_reload_pressed)
	_hud.pause_pressed.connect(_toggle_pause)


func _refresh_weapon_model() -> void:
	if _weapon_node != null and is_instance_valid(_weapon_node):
		_weapon_node.queue_free()
	_weapon_node = WeaponModels.build(_weapon.weapon_id)
	_weapon_node.position = _weapon_base_pos
	_weapon_node.rotation_degrees = Vector3(2.0, -3.0, 0.0)
	_camera.add_child(_weapon_node)


func _unhandled_input(event: InputEvent) -> void:
	if _paused:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.index == 0:
			_drag_active = touch.pressed
	elif event is InputEventScreenDrag:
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
	var sens := LOOK_SENSITIVITY * float(SettingsStore.get_value("look_sensitivity"))
	if not _ar_enabled:
		_yaw -= relative.x * sens
	_pitch = clampf(_pitch - relative.y * sens, -PITCH_LIMIT, PITCH_LIMIT)


func _process(delta: float) -> void:
	if _paused:
		return
	_elapsed += delta
	_weapon.tick(delta)
	_player_health.tick(delta)
	_rules.tick(delta)

	# Weapon sway / recoil recovery
	_recoil = lerpf(_recoil, 0.0, clampf(delta * 12.0, 0.0, 1.0))
	_kick = lerpf(_kick, 0.0, clampf(delta * 9.0, 0.0, 1.0))
	var bob := sin(_elapsed * 1.8) * 0.004
	if _weapon_node != null and is_instance_valid(_weapon_node):
		_weapon_node.position = _weapon_base_pos + Vector3(0, bob - _kick * 0.02, _recoil * 0.09)
		_weapon_node.rotation_degrees = Vector3(2.0 + _recoil * 7.0, -3.0, 0.0)

	# Player respawn
	if not _player_health.alive:
		_player_respawn_left -= delta
		if _player_respawn_left <= 0.0:
			_player_health.respawn()
			_hud.show_message("", 0.01)
			_hud.add_feed("RESPAWNED", UIStyle.GREEN)

	# Camera pose: AR tracking owns the world transform; desktop fallback uses
	# touch-look in a conventional simulated range.
	if _ar_enabled:
		_update_ar_camera()
		_camera.rotation = Vector3(_pitch, 0, 0)
	else:
		_player_root.position = Vector3(0, 1.6, 0)
		_player_root.rotation = Vector3(0, _yaw, 0)
		_camera.rotation = Vector3(_pitch, 0, 0)

	_update_virtual_target_lock(delta)
	_update_hud()


func _update_virtual_target_lock(delta: float) -> void:
	_target_scan_timer += delta
	if _target_scan_timer < 0.08:
		return
	_target_scan_timer = 0.0
	_locked_bot_id = ""
	_locked_distance = 0.0
	if _camera == null or not is_instance_valid(_camera):
		_hud.set_target_lock("", 0.0, false)
		return
	# Only game-created PracticeBot collision volumes are considered. No camera/person detection.
	var origin := _camera.global_position
	var end := origin + _get_camera_forward() * 80.0
	var query := PhysicsRayQueryParameters3D.create(origin, end, 2)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit.get("collider")
		if collider != null and collider.has_meta("bot"):
			var bot: PracticeBot = collider.get_meta("bot")
			if bot != null and bot.zone_visible_in_tree():
				_locked_bot_id = bot.bot_id
				_locked_distance = origin.distance_to(hit["position"])
	_hud.set_target_lock(_locked_bot_id, _locked_distance, _locked_bot_id != "")


func _get_camera_forward() -> Vector3:
	return -_camera.global_transform.basis.z.normalized()


func _on_fire_pressed() -> void:
	if _paused or not _player_health.alive:
		return
	if not _weapon.try_fire(_player_health.alive):
		if _weapon.ammo <= 0 and not _weapon.reloading:
			Sound.play("dry_fire", -8.0)
			_start_reload()
		return
	_fire_shot()


func _start_reload() -> void:
	if _weapon.start_reload():
		Sound.play_reload(_weapon.weapon_id)
		_hud.show_message("RELOADING", 0.4)


func _on_reload_pressed() -> void:
	if _paused or not _player_health.alive:
		return
	_start_reload()


func _fire_shot() -> void:
	var origin := _camera.global_position
	var forward := _get_camera_forward()
	var weapon := _weapon.weapon
	var color: Color = weapon["color"]
	Sound.play_weapon(_weapon.weapon_id)
	_recoil = 1.0
	_kick = 1.0
	if bool(SettingsStore.get_value("haptics")):
		Input.vibrate_handheld(18)

	var muzzle_world := origin + forward * 0.35
	if _weapon_node != null and _weapon_node.has_node("Muzzle"):
		muzzle_world = (_weapon_node.get_node("Muzzle") as Node3D).global_position
	_effects.spawn_flash(_camera, Color(1.0, 0.85, 0.6), Vector3(0.26, -0.2, -0.8))

	var pellets := int(weapon["pellets"])
	var max_range := float(weapon["max_range"])
	var spread := float(weapon["spread"])
	var any_hit := false
	var any_kill := false
	for p in range(pellets):
		var dir := WeaponController.spread_direction(forward, spread)
		# Touch aim assist: snap to a bot close to the crosshair.
		if _aim_assist_enabled and p == 0:
			var assisted := _aim_assist_direction(origin, forward)
			if assisted != Vector3.ZERO:
				dir = WeaponController.spread_direction(assisted, 0.25)
		var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range, 2)
		query.collide_with_bodies = true
		query.collide_with_areas = false
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		var end_point := origin + dir * max_range
		if not hit.is_empty():
			end_point = hit["position"]
			var collider: Object = hit["collider"]
			if collider != null and collider.has_meta("bot"):
				var bot: PracticeBot = collider.get_meta("bot")
				var zone := str(collider.get_meta("zone"))
				if bot != null and bot.zone_visible_in_tree():
					var dmg := HitValidator.compute_damage(_weapon.weapon_id, 1.0)
					_rules.register_damage("player", bot.bot_id)
					var result := bot.take_hit(zone, float(dmg["damage"]), float(dmg["shield_damage"]), "player")
					any_hit = true
					if bool(result.get("blocked", false)):
						_hud.show_hitmarker(false)
						_effects.spawn_impact(end_point, Color(0.6, 0.8, 1.0), 0.3)
					else:
						_effects.spawn_impact(end_point, color, 0.45)
						Sound.play("hit" if float(result.get("shield_absorbed", 0.0)) <= 0.0 else "shield_hit", -4.0)
						if bool(result.get("killed", false)):
							any_kill = true
						else:
							_hud.show_hitmarker(false)
			else:
				_effects.spawn_impact(end_point, color, 0.3)
		_effects.spawn_beam(muzzle_world, end_point, color, float(weapon["beam_width"]), 0.08)
	if any_hit:
		_shots_hit += 1
	if any_kill:
		_hud.show_hitmarker(true)
		Sound.play("elimination", -3.0)
	if bool(SettingsStore.get_value("haptics")) and any_hit:
		Input.vibrate_handheld(35)
	_update_hud()


func _aim_assist_direction(origin: Vector3, forward: Vector3) -> Vector3:
	var best_dir := Vector3.ZERO
	var best_angle := deg_to_rad(AIM_ASSIST_DEGREES)
	for bot in _bots:
		if not bot.zone_visible_in_tree():
			continue
		var to_target: Vector3 = bot.get_center() - origin
		var angle := forward.angle_to(to_target.normalized())
		if angle < best_angle:
			# Line of sight check against other bots is not needed in open range.
			best_angle = angle
			best_dir = to_target.normalized()
	return best_dir


func _on_bot_died(bot: PracticeBot, _zone: String, _killer_is_player: bool) -> void:
	_effects.spawn_elimination(bot.get_center(), AtlasConstants.team_color(bot.team))
	var result := _rules.register_kill("player", bot.bot_id)
	if _hud != null:
		_hud.add_feed("YOU  ▸  %s" % bot.player_name, AtlasConstants.team_color(bot.team))
		if int(result.get("streak", 0)) >= 3:
			_hud.show_message("KILL STREAK  x%d" % int(result["streak"]), 1.2)


func _on_bot_fired(bot: PracticeBot, hit_chance: float) -> void:
	if not _player_health.alive or _paused:
		return
	var muzzle := bot.get_center() + Vector3(0.25, 0.25, 0.0)
	var target := _camera.global_position + Vector3(0, -0.15, 0)
	var color := AtlasConstants.team_color(bot.team)
	if randf() <= hit_chance:
		_effects.spawn_beam(muzzle, target, color, 0.03, 0.1)
		_effects.spawn_impact(target, color, 0.3, 0.15)
		var result := _player_health.apply_damage(8.0, 5.0, bot.bot_id)
		if not bool(result.get("blocked", false)):
			_hud.show_damage_flash()
			Sound.play("shield_hit" if float(result.get("shield_absorbed", 0.0)) > 0.0 else "hit", -6.0)
			if bool(result.get("killed", false)):
				_on_player_eliminated(bot)
	else:
		var miss_point := target + Vector3(randf_range(-1.2, 1.2), randf_range(-0.8, 1.0), -1.5)
		_effects.spawn_beam(muzzle, miss_point, color, 0.025, 0.08)


func _on_player_eliminated(killer: PracticeBot) -> void:
	_player_respawn_left = 2.5
	_rules.register_kill(killer.bot_id, "player")
	_hud.show_message("ELIMINATED BY %s  ·  RESPAWNING…" % killer.player_name, 2.4)
	Sound.play("elimination", 0.0)
	if bool(SettingsStore.get_value("haptics")):
		Input.vibrate_handheld(120)


func _update_hud() -> void:
	if _hud == null:
		return
	_hud.set_vitals(_player_health.health, _player_health.shield)
	_hud.set_weapon(_weapon.weapon_id, _weapon.ammo, _weapon.magazine, _weapon.reloading, _weapon.reload_left)
	var player_stats: Dictionary = _rules.players.get("player", {})
	var kills := int(player_stats.get("kills", 0))
	var deaths := int(player_stats.get("deaths", 0))
	_hud.set_scores(kills, deaths, AtlasConstants.GameMode.PRACTICE)
	_hud.set_timer(_format_time(_elapsed))
	var ar_status := ("CAMERA AR " + PlatformAR.tracking_state_name()) if _ar_enabled else "SIMULATED RANGE"
	var status_color := UIStyle.GREEN if _ar_enabled and PlatformAR.is_tracking() else UIStyle.AMBER if _ar_enabled else UIStyle.MUTED
	_hud.set_status("%s · PRACTICE · X%d" % [ar_status, int(player_stats.get("streak", 0))], status_color)
	# Target indicators for registered participants.
	var cam := _camera
	var viewport_size := get_viewport().get_visible_rect().size
	var indicators: Array = []
	for bot in _bots:
		if not bot.zone_visible_in_tree():
			continue
		var center: Vector3 = bot.get_center()
		if cam.is_position_behind(center):
			continue
		var screen: Vector2 = cam.unproject_position(center)
		if screen.x < -60 or screen.y < -60 or screen.x > viewport_size.x + 60 or screen.y > viewport_size.y + 60:
			continue
		indicators.append({
			"pos": screen,
			"label": bot.player_name,
			"color": AtlasConstants.team_color(bot.team),
			"health": bot.health.health_fraction(),
			"target": bot.is_registered_participant and bot.is_active_participant,
		})
	_hud.set_indicators(indicators)


func _format_time(seconds: float) -> String:
	var s := int(seconds)
	return "%02d:%02d" % [s / 60, s % 60]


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
	(_pause_menu as ColorRect).color = Color(0, 0, 0, 0.72)
	_pause_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_pause_menu)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_menu.add_child(center)
	var panel := UIStyle.panel(Color(1, 1, 1, 0.12), 26)
	center.add_child(panel)
	var col := UIStyle.vbox(12)
	col.custom_minimum_size = Vector2(320, 0)
	panel.add_child(col)
	col.add_child(UIStyle.label("PAUSED", 30, UIStyle.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UIStyle.spacer(4))
	var resume := UIStyle.button("RESUME", UIStyle.GREEN)
	resume.pressed.connect(_resume)
	col.add_child(resume)
	var exit := UIStyle.button("END SESSION", UIStyle.RED)
	exit.pressed.connect(_exit_to_menu)
	col.add_child(exit)


func _exit_to_menu() -> void:
	_paused = false
	Sound.stop_ambient()
	var player_stats: Dictionary = _rules.players.get("player", {})
	var summary := {
		"mode": "practice",
		"online": false,
		"kills": int(player_stats.get("kills", 0)),
		"deaths": int(player_stats.get("deaths", 0)),
		"assists": int(player_stats.get("assists", 0)),
		"score": int(player_stats.get("kills", 0)) * 100,
		"shots_fired": _weapon.shots_fired,
		"shots_hit": _shots_hit,
		"accuracy": float(_shots_hit) / maxf(1.0, float(_weapon.shots_fired)),
		"duration": _elapsed,
		"win": int(player_stats.get("kills", 0)) > int(player_stats.get("deaths", 0)),
		"best_streak": int(player_stats.get("best_streak", 0)),
		"players": [],
	}
	exit_requested.emit(summary)


func _exit_tree() -> void:
	Sound.stop_ambient()
	if _ar_enabled:
		PlatformAR.stop_camera()
