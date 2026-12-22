class_name PracticeBot
extends Node3D
## Practice range combat robot. It is a registered practice participant with
## team, health, shield and body hit zones (head, torso, arms, legs).
## Practice mode uses these robots because a single phone cannot be in a real
## world battle against itself; real matches use AI-detected consenting players.

signal died(bot: PracticeBot, attacker_zone: String, killer_is_player: bool)
signal bot_fired(bot: PracticeBot, hit_chance: float)

const BOT_NAMES := ["VANGUARD", "RAZOR", "NOMAD", "ONYX", "VECTOR", "ECHO"]

var bot_id: String = ""
var player_name: String = "BOT"
var team: int = AtlasConstants.Team.BLUE
var health: HealthSystem = HealthSystem.new()
var is_registered_participant: bool = true
var is_active_participant: bool = true
var home: Vector3 = Vector3.ZERO
var strafe_phase: float = 0.0
var strafe_speed: float = 0.9
var strafe_range: float = 2.2
var move_axis: Vector3 = Vector3.RIGHT
var respawn_left: float = 0.0
var fire_timer: float = 0.0
var fire_interval: float = 2.6
var accuracy: float = 0.5
var skill: float = 1.0
var _visual: Node3D
var _zones: Array = []
var _name_label: Label3D
var _ring: MeshInstance3D
var _target_pos: Vector3 = Vector3.ZERO
var _target_phase: float = 0.0


func setup(id: String, display_name: String, bot_team: int, pos: Vector3, difficulty: float = 1.0) -> void:
	bot_id = id
	player_name = display_name
	team = bot_team
	home = pos
	skill = difficulty
	position = pos
	accuracy = clampf(0.32 + 0.12 * difficulty, 0.2, 0.7)
	fire_interval = clampf(3.2 - 0.35 * difficulty, 1.6, 3.6)
	strafe_speed = 0.7 + 0.25 * difficulty
	strafe_phase = randf() * TAU
	movement_axis_pick()
	_build_visual()
	health.reset()
	fire_timer = randf_range(1.5, fire_interval + 1.0)


func movement_axis_pick() -> void:
	var angle := randf_range(-PI, PI)
	move_axis = Vector3(cos(angle), 0, sin(angle))


func _mat(color: Color, emission: float = 0.0, metallic: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = 0.5
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


func _part_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_visual() -> void:
	var team_col := AtlasConstants.team_color(team)
	var armor := _mat(Color(0.10, 0.105, 0.125), 0.0, 0.7)
	var plate := _mat(Color(0.2, 0.21, 0.24), 0.0, 0.8)
	var glow := _mat(team_col, 3.0, 0.1)

	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	# Torso (y 0.95..1.5)
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.23
	torso_mesh.height = 0.72
	torso_mesh.radial_segments = 12
	torso_mesh.rings = 4
	_part_mesh(_visual, torso_mesh, Vector3(0, 1.2, 0), armor)
	var chest := BoxMesh.new()
	chest.size = Vector3(0.36, 0.26, 0.12)
	_part_mesh(_visual, chest, Vector3(0, 1.3, -0.17), plate)
	var core := BoxMesh.new()
	core.size = Vector3(0.16, 0.07, 0.04)
	_part_mesh(_visual, core, Vector3(0, 1.3, -0.24), glow)
	# Shoulder pads
	for sx in [-1.0, 1.0]:
		var pad := BoxMesh.new()
		pad.size = Vector3(0.16, 0.14, 0.24)
		_part_mesh(_visual, pad, Vector3(0.29 * sx, 1.47, 0), plate)
		var arm := CapsuleMesh.new()
		arm.radius = 0.075
		arm.height = 0.62
		arm.radial_segments = 8
		arm.rings = 2
		_part_mesh(_visual, arm, Vector3(0.33 * sx, 1.12, -0.04), armor)
	# Head
	var head := SphereMesh.new()
	head.radius = 0.155
	head.height = 0.33
	head.radial_segments = 12
	head.rings = 6
	_part_mesh(_visual, head, Vector3(0, 1.68, 0), armor)
	var visor := BoxMesh.new()
	visor.size = Vector3(0.22, 0.06, 0.08)
	_part_mesh(_visual, visor, Vector3(0, 1.69, -0.13), glow)
	# Legs (y 0..0.9)
	for sx in [-1.0, 1.0]:
		var leg := CapsuleMesh.new()
		leg.radius = 0.105
		leg.height = 0.86
		leg.radial_segments = 8
		leg.rings = 2
		_part_mesh(_visual, leg, Vector3(0.12 * sx, 0.46, 0), armor)
		var shin := BoxMesh.new()
		shin.size = Vector3(0.15, 0.3, 0.1)
		_part_mesh(_visual, shin, Vector3(0.12 * sx, 0.3, -0.07), plate)
	# Team ring at the feet
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.5
	torus.rings = 20
	torus.ring_segments = 6
	_ring.mesh = torus
	_ring.material_override = _mat(team_col, 2.2, 0.1)
	_ring.position = Vector3(0, 0.04, 0)
	_ring.scale = Vector3(1, 0.25, 1)
	add_child(_ring)

	# Name label
	_name_label = Label3D.new()
	_name_label.text = "%s  [%s]" % [player_name, AtlasConstants.team_to_string(team)]
	_name_label.font_size = 40
	_name_label.pixel_size = 0.0022
	_name_label.position = Vector3(0, 2.08, 0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.modulate = team_col
	_name_label.no_depth_test = true
	add_child(_name_label)

	# Hit zones
	_add_zone("head", _sphere_shape(0.17), Vector3(0, 1.68, 0))
	_add_zone("torso", _capsule_shape(0.26, 0.78), Vector3(0, 1.2, 0))
	_add_zone("arm", _box_shape(Vector3(0.3, 0.62, 0.2)), Vector3(-0.33, 1.12, -0.02))
	_add_zone("arm", _box_shape(Vector3(0.3, 0.62, 0.2)), Vector3(0.33, 1.12, -0.02))
	_add_zone("leg", _box_shape(Vector3(0.5, 0.9, 0.3)), Vector3(0, 0.46, 0))


func _sphere_shape(radius: float) -> Shape3D:
	var s := SphereShape3D.new()
	s.radius = radius
	return s


func _capsule_shape(radius: float, height: float) -> Shape3D:
	var s := CapsuleShape3D.new()
	s.radius = radius
	s.height = height
	return s


func _box_shape(size: Vector3) -> Shape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s


func _add_zone(zone_name: String, shape: Shape3D, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Zone_" + zone_name
	body.position = pos
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("bot", self)
	body.set_meta("zone", zone_name)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_visual.add_child(body)
	_zones.append(body)


func zone_visible_in_tree() -> bool:
	return is_inside_tree() and visible and health.alive


func _process(delta: float) -> void:
	# Health tick for shield regen
	health.tick(delta)
	if not health.alive:
		respawn_left -= delta
		if respawn_left <= 0.0:
			respawn()
		return

	# Strafe around the home position
	_target_phase += delta * strafe_speed
	var offset := move_axis * sin(_target_phase) * strafe_range
	var new_pos := home + offset
	new_pos.x = clampf(new_pos.x, -14.0, 14.0)
	new_pos.z = clampf(new_pos.z, -30.0, -3.5)
	position = new_pos
	# Face the player (origin)
	var look_target := Vector3(0, position.y + 1.2, 1.6)
	if position.distance_to(look_target) > 0.2:
		var yaw := atan2(look_target.x - position.x, look_target.z - position.z)
		rotation.y = yaw + PI

	# Return fire
	fire_timer -= delta
	if fire_timer <= 0.0:
		fire_timer = fire_interval * randf_range(0.8, 1.25)
		bot_fired.emit(self, accuracy)


func respawn() -> void:
	health.respawn()
	visible = true
	_set_zones_active(true)
	home = _pick_home()
	position = home
	respawn_left = 0.0
	fire_timer = randf_range(1.2, fire_interval)
	_target_phase = randf() * TAU
	movement_axis_pick()
	if _name_label != null:
		_name_label.visible = true


func _pick_home() -> Vector3:
	var spots := [
		Vector3(-9, 0, -8), Vector3(-4, 0, -11), Vector3(1, 0, -9),
		Vector3(6, 0, -12), Vector3(11, 0, -8), Vector3(-2, 0, -16),
		Vector3(5, 0, -18), Vector3(-8, 0, -15), Vector3(0, 0, -6.5),
	]
	var index := randi() % spots.size()
	return spots[index]


func _set_zones_active(active: bool) -> void:
	for z in _zones:
		if is_instance_valid(z):
			z.collision_layer = 2 if active else 0
			(z.get_child(0) as CollisionShape3D).set_deferred("disabled", not active)


func take_hit(zone_name: String, raw_damage: float, shield_damage: float, attacker_id: String) -> Dictionary:
	var multiplier := 1.0
	var kill_zone := zone_name == "head" or zone_name == "torso"
	if not kill_zone:
		multiplier = 0.7
	var result := health.apply_damage(raw_damage, shield_damage, attacker_id, multiplier)
	result["zone"] = zone_name
	result["kill_zone"] = kill_zone
	result["player_name"] = player_name
	if bool(result.get("killed", false)):
		_die()
	return result


func _die() -> void:
	visible = false
	_set_zones_active(false)
	respawn_left = MatchRules.RESPAWN_TIME
	fire_timer = 999.0
	if _name_label != null:
		_name_label.visible = false
	died.emit(self, "", true)


func force_kill(attacker_zone: String = "") -> void:
	if not health.alive:
		return
	health.alive = false
	_die()


func get_center() -> Vector3:
	return global_position + Vector3(0, 1.25, 0)


func get_head_position() -> Vector3:
	return global_position + Vector3(0, 1.68, 0)
