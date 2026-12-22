class_name EffectPool
extends Node3D
## Pooled mobile-friendly visual effects: laser beams, muzzle flashes,
## energy impacts, shield bursts, elimination rings. No per-shot allocation.

const BEAM_POOL := 16
const IMPACT_POOL := 14
const FLASH_POOL := 6

var _beams: Array = []
var _impacts: Array = []
var _flashes: Array = []
var _beam_cursor: int = 0
var _impact_cursor: int = 0
var _flash_cursor: int = 0


func _ready() -> void:
	for i in range(BEAM_POOL):
		_beams.append(_make_beam())
	for i in range(IMPACT_POOL):
		_impacts.append(_make_impact())
	for i in range(FLASH_POOL):
		_flashes.append(_make_flash())


func _emissive(color: Color, energy: float = 4.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	return mat


func _make_beam() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1, 1, 1)
	mi.mesh = mesh
	mi.material_override = _emissive(Color(1, 0.3, 0.3), 5.0)
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _make_impact() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 10
	mesh.rings = 6
	mi.mesh = mesh
	mi.material_override = _emissive(Color(1, 0.5, 0.4), 6.0)
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _make_flash() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	mi.mesh = mesh
	mi.material_override = _emissive(Color(1, 0.9, 0.7), 7.0)
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _random_color(base: Color) -> Color:
	return Color(clampf(base.r * randf_range(0.85, 1.15), 0.0, 1.0), clampf(base.g * randf_range(0.85, 1.15), 0.0, 1.0), clampf(base.b * randf_range(0.85, 1.15), 0.0, 1.0), 1.0)


func spawn_beam(from: Vector3, to: Vector3, color: Color, width: float = 0.035, duration: float = 0.09) -> void:
	var beam: MeshInstance3D = _beams[_beam_cursor]
	_beam_cursor = (_beam_cursor + 1) % BEAM_POOL
	var dir := to - from
	var length := dir.length()
	if length < 0.05:
		return
	beam.visible = true
	beam.global_position = from + dir * 0.5
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	beam.look_at(to, up)
	beam.scale = Vector3(width, width, length)
	var mat := beam.material_override as StandardMaterial3D
	mat.albedo_color = _random_color(color)
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 6.0
	_fade_out(beam, duration)


func spawn_impact(pos: Vector3, color: Color, size: float = 0.5, duration: float = 0.22) -> void:
	var impact: MeshInstance3D = _impacts[_impact_cursor]
	_impact_cursor = (_impact_cursor + 1) % IMPACT_POOL
	impact.visible = true
	impact.global_position = pos
	impact.scale = Vector3.ONE * size
	var mat := impact.material_override as StandardMaterial3D
	mat.albedo_color = _random_color(color)
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 7.0
	_fade_out(impact, duration)


func spawn_elimination(pos: Vector3, color: Color) -> void:
	spawn_impact(pos, color, 1.6, 0.5)
	spawn_impact(pos + Vector3(0, 0.4, 0), Color(color.r, color.g, color.b, 0.8), 1.0, 0.4)
	spawn_impact(pos, Color(1, 0.9, 0.8), 0.7, 0.3)


func spawn_flash(parent_node: Node3D, color: Color, offset: Vector3 = Vector3.ZERO) -> void:
	var flash: MeshInstance3D = _flashes[_flash_cursor]
	_flash_cursor = (_flash_cursor + 1) % FLASH_POOL
	flash.visible = true
	if parent_node != null and parent_node.is_inside_tree():
		flash.global_position = parent_node.global_transform * offset
	else:
		flash.global_position = offset
	flash.scale = Vector3.ONE * 0.16
	var mat := flash.material_override as StandardMaterial3D
	mat.albedo_color = Color(color.r, color.g, color.b, 1.0)
	mat.emission = mat.albedo_color
	_fade_out(flash, 0.07)


func _fade_out(node: MeshInstance3D, duration: float) -> void:
	var mat := node.material_override as StandardMaterial3D
	if mat == null:
		return
	var base_alpha := mat.albedo_color.a
	var tween := create_tween()
	tween.tween_method(func(t: float):
		if is_instance_valid(node) and is_instance_valid(mat):
			var c := mat.albedo_color
			c.a = base_alpha * (1.0 - t)
			mat.albedo_color = c
			mat.emission = c
	, 0.0, 1.0, duration)
	tween.tween_callback(func():
		if is_instance_valid(node):
			node.visible = false
	)
