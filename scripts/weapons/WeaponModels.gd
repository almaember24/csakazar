class_name WeaponModels
extends RefCounted
## Builds procedural 3D weapon models from primitives. Mobile-friendly:
## low polygon count, emissive accents, no external meshes needed.

const DARK_METAL := Color(0.09, 0.095, 0.11)
const LIGHT_METAL := Color(0.18, 0.19, 0.22)


static func _mat(color: Color, emission: float = 0.0, metallic: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = 0.45
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


static func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _cyl(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, rot_deg: Vector3 = Vector3(90, 0, 0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 6
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func build(weapon_id: String) -> Node3D:
	## Returns a weapon node. The muzzle is at local (0, 0, -0.55..-0.9).
	var w := WeaponDB.get_weapon(weapon_id)
	var accent: Color = w["color"]
	var shape := str(w["model_shape"])
	var root := Node3D.new()
	root.name = "WeaponModel_" + weapon_id
	var dark := _mat(DARK_METAL)
	var light := _mat(LIGHT_METAL)
	var glow := _mat(accent, 3.5, 0.2)

	match shape:
		"blaster":
			_box(root, Vector3(0, 0, -0.20), Vector3(0.07, 0.09, 0.46), dark)
			_box(root, Vector3(0, 0.055, -0.18), Vector3(0.035, 0.03, 0.34), light)
			_cyl(root, Vector3(0, 0, -0.50), 0.022, 0.20, light)
			_cyl(root, Vector3(0, 0, -0.61), 0.026, 0.04, glow)
			_box(root, Vector3(0, -0.10, 0.02), Vector3(0.05, 0.14, 0.07), dark, Vector3(-18, 0, 0))
			_box(root, Vector3(0, 0.03, -0.10), Vector3(0.075, 0.02, 0.14), glow)
		"cannon":
			_box(root, Vector3(0, 0, -0.22), Vector3(0.12, 0.14, 0.56), dark)
			_cyl(root, Vector3(0, 0.0, -0.62), 0.062, 0.36, light)
			_cyl(root, Vector3(0, 0.0, -0.80), 0.07, 0.06, glow)
			_cyl(root, Vector3(0, 0.0, -0.46), 0.075, 0.08, dark)
			_box(root, Vector3(0, -0.12, 0.05), Vector3(0.06, 0.16, 0.08), dark, Vector3(-16, 0, 0))
			_box(root, Vector3(0, 0.09, -0.20), Vector3(0.06, 0.035, 0.30), glow)
		"sniper":
			_box(root, Vector3(0, 0, -0.28), Vector3(0.055, 0.085, 0.74), dark)
			_cyl(root, Vector3(0, 0.01, -0.78), 0.018, 0.46, light)
			_cyl(root, Vector3(0, 0.01, -1.01), 0.024, 0.04, glow)
			_cyl(root, Vector3(0, 0.085, -0.30), 0.028, 0.26, light)
			_cyl(root, Vector3(0.0, 0.085, -0.44), 0.036, 0.02, glow)
			_box(root, Vector3(0, -0.10, 0.04), Vector3(0.045, 0.14, 0.07), dark, Vector3(-14, 0, 0))
			_box(root, Vector3(0, 0.0, 0.10), Vector3(0.06, 0.10, 0.18), light)
		"experimental":
			_box(root, Vector3(0, 0, -0.20), Vector3(0.085, 0.10, 0.50), dark)
			_sphere(root, Vector3(0, 0.02, -0.36), 0.075, glow)
			_cyl(root, Vector3(0, 0.02, -0.50), 0.03, 0.16, light)
			for i in range(3):
				var a := deg_to_rad(120.0 * i)
				_cyl(root, Vector3(cos(a) * 0.075, 0.02 + sin(a) * 0.075, -0.40), 0.014, 0.24, light)
				_sphere(root, Vector3(cos(a) * 0.075, 0.02 + sin(a) * 0.075, -0.53), 0.018, glow)
			_box(root, Vector3(0, -0.10, 0.02), Vector3(0.05, 0.14, 0.07), dark, Vector3(-18, 0, 0))
		_:
			# Standard rifle
			_box(root, Vector3(0, 0, -0.24), Vector3(0.065, 0.10, 0.62), dark)
			_box(root, Vector3(0, 0.02, -0.58), Vector3(0.045, 0.055, 0.22), light)
			_cyl(root, Vector3(0, 0.02, -0.76), 0.020, 0.24, light)
			_cyl(root, Vector3(0, 0.02, -0.89), 0.027, 0.04, glow)
			_box(root, Vector3(0, 0.075, -0.22), Vector3(0.03, 0.03, 0.26), light)
			_box(root, Vector3(0, 0.065, -0.36), Vector3(0.02, 0.025, 0.05), glow)
			_box(root, Vector3(0, -0.11, 0.02), Vector3(0.05, 0.15, 0.075), dark, Vector3(-18, 0, 0))
			_box(root, Vector3(0, -0.04, 0.08), Vector3(0.055, 0.10, 0.16), light)
			_box(root, Vector3(0, 0.02, -0.10), Vector3(0.07, 0.025, 0.20), glow)

	# Muzzle marker node for effects.
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0.01, muzzle_z(weapon_id))
	root.add_child(muzzle)

	# Recoil pivot metadata.
	root.set_meta("accent", accent)
	root.set_meta("rest_position", Vector3.ZERO)
	return root


static func muzzle_z(weapon_id: String) -> float:
	var w := WeaponDB.get_weapon(weapon_id)
	match str(w["model_shape"]):
		"cannon":
			return -0.86
		"sniper":
			return -1.05
		"blaster":
			return -0.64
		"experimental":
			return -0.58
		_:
			return -0.93
