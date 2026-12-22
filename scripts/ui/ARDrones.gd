extends Control
## Drónok a valódi kameraképen, kétkezes fegyvertartás, újratöltés.
signal quit_pressed
signal scored(total: int)
var rivals := ""
var time_left := -1.0  # -1: gyakorlás, időkorlát nélkül
var armed := false
signal tagged(id: String)
signal posed(pos: Vector3)
var duel := false
signal calibrated
var is_host := false
var waiting := false  # vendég: a host még nem jelölte ki a pontot
var send_in := 0.0
var space := preload("res://scripts/combat/SharedSpace.gd").new()
var note := ""
var feed := TextureRect.new()
var cam := Camera3D.new()
var rig := Node3D.new()      # fegyver + kezek
var cell := Node3D.new()     # tár + bal kéz (újratöltéskor mozog)
var drones: Array[Node3D] = []
var ammo := 12
var score := 0
var reloading := false
var kick := 0.0
var t := 0.0
var info: Label
var count: Label

func _mat(c: Color, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	if glow:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.0
	return m

func _mesh(to: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	to.add_child(mi)

func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c

func _drone() -> Node3D:
	var d := Node3D.new()
	var body := SphereMesh.new()
	body.radius = 0.16
	body.height = 0.2
	_mesh(d, body, Vector3.ZERO, _mat(Color("3a3d40")))
	var eye := SphereMesh.new()
	eye.radius = 0.045
	eye.height = 0.09
	_mesh(d, eye, Vector3(0, 0, 0.15), _mat(Color("ff5a1f"), true))
	var rotor := CylinderMesh.new()
	rotor.top_radius = 0.11
	rotor.bottom_radius = 0.11
	rotor.height = 0.008
	for x in [-0.27, 0.27]:
		for z in [-0.2, 0.2]:
			_mesh(d, _capsule(0.012, 0.32), Vector3(x / 2, 0, z / 2), _mat(Color("222426")), Vector3(90, rad_to_deg(atan2(x, z)), 0))
			_mesh(d, rotor, Vector3(x, 0.04, z), _mat(Color("15161780")))
	return d

func _spawn(d: Node3D) -> void:
	var yaw := cam.rotation.y + randf_range(-0.7, 0.7)
	d.set_meta("home", cam.position + Vector3(-sin(yaw), randf_range(-0.1, 0.35), -cos(yaw)) * Vector3(4, 2, 4))
	d.set_meta("phase", randf() * TAU)

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var black := ColorRect.new()
	black.color = Color("101112")
	for c in [black, feed]:
		c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(c)
	feed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	feed.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(box)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	box.add_child(vp)
	vp.add_child(cam)
	cam.fov = 60
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	sun.light_energy = 1.6
	vp.add_child(sun)
	for i in (0 if duel else 4):
		var d := _drone()
		vp.add_child(d)
		drones.append(d)
		_spawn(d)

	cam.add_child(rig)
	var gun: Node3D = load("res://assets/models/menu_gun.glb").instantiate()
	var holder := Node3D.new()
	holder.add_child(gun)
	rig.add_child(holder)
	var bounds := AABB()
	for mi in gun.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = mi.transform
		var n: Node = mi.get_parent()
		while n != gun:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		bounds = xf * mi.get_aabb() if bounds.size == Vector3.ZERO else bounds.merge(xf * mi.get_aabb())
	gun.position = -bounds.get_center()
	holder.scale = Vector3.ONE * (0.34 / bounds.get_longest_axis_size())
	holder.rotation_degrees.y = 90 if bounds.size.x >= bounds.size.z else 180
	var skin := _mat(Color("2b2a28"))   # kesztyű
	var sleeve := _mat(Color("3c4033"))
	_mesh(rig, _capsule(0.035, 0.12), Vector3(0.015, -0.075, 0.1), skin, Vector3(25, 0, 0))
	_mesh(rig, _capsule(0.048, 0.34), Vector3(0.09, -0.17, 0.24), sleeve, Vector3(50, 25, 0))
	rig.add_child(cell)
	_mesh(cell, _capsule(0.033, 0.11), Vector3(-0.03, -0.095, 0.11), skin, Vector3(10, 0, -55))
	_mesh(cell, _capsule(0.046, 0.36), Vector3(-0.17, -0.18, 0.22), sleeve, Vector3(55, -40, 0))

	info = UIStyle.label("", 20, UIStyle.WHITE)
	info.position = Vector2(32, 24)
	add_child(info)
	var cross := UIStyle.label("+", 44, UIStyle.WHITE)
	cross.set_anchors_and_offsets_preset(PRESET_CENTER)
	add_child(cross)
	count = UIStyle.label("", 52, UIStyle.WHITE)
	_corner(count, Vector2(-240, -330), Vector2(200, 64))
	for spec in [["FIRE", Vector2(-240, -240), 200, _fire], ["RELOAD", Vector2(-390, -170), 130, _reload], ["EXIT", Vector2(-130, -690), 90, func(): quit_pressed.emit()]]:
		var b := Button.new()
		b.text = spec[0]
		b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		var sb := UIStyle.stylebox(Color(0.05, 0.04, 0.03, 0.55), Color.WHITE, 0, 0, 0)
		sb.set_corner_radius_all(100)
		for state in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(state, sb)
		b.pressed.connect(spec[3])
		_corner(b, spec[1], Vector2.ONE * spec[2])
	var warn := ColorRect.new()
	warn.color = Color(0.05, 0.04, 0.03, 0.96)
	warn.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(warn)
	var text := UIStyle.label(("Aim only at players in this match who agreed to play. Never at anyone else.\n" if duel else "SHOOT ONLY THE DRONES. Never aim at people.\n") + "Play in a safe, open place that is not moving: no cars, trains or buses.\nStay away from roads and stairs. Look up from the screen when you walk.", 28, UIStyle.WHITE)
	text.position = Vector2(80, 180)
	warn.add_child(text)
	var ok := Button.new()
	ok.text = "I UNDERSTAND"
	ok.position = Vector2(80, 420)
	ok.size = Vector2(360, 100)
	ok.pressed.connect(func():
		warn.queue_free()
		armed = true
		PlatformAR.initialize_ar()
		VisionService.initialize_model())
	warn.add_child(ok)

func _corner(c: Control, pos: Vector2, dim: Vector2) -> void:
	add_child(c)
	c.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	c.offset_left = pos.x
	c.offset_top = pos.y
	c.offset_right = pos.x + dim.x
	c.offset_bottom = pos.y + dim.y

func _fire() -> void:
	if reloading or not armed or time_left == 0.0:
		return
	if ammo == 0:
		_reload()
		return
	if duel and not space.ready:
		if waiting:
			return
		if PlatformAR.get_device_pose().get("valid", false):
			space.calibrate(cam.position, cam.rotation.y)
			calibrated.emit()
		else:
			note = "Tracking not ready, move the phone slowly"
		return
	ammo -= 1
	kick = 1.0
	if duel:
		var who: String = space.ray_hit(space.to_shared(cam.position), space.dir_to_shared(-cam.global_transform.basis.z), Time.get_ticks_msec())
		if who != "" and _person_centered():
			note = "HIT"
			tagged.emit(who)
			return
		note = ""
	var from := cam.position
	var dir := -cam.global_transform.basis.z
	for d in drones:
		var along := (d.position - from).dot(dir)
		if along > 0 and (d.position - from - dir * along).length() < 0.3:
			score += 1
			scored.emit(score)
			_spawn(d)
			return

func _reload() -> void:
	if reloading or ammo == 12:
		return
	reloading = true
	var tw := create_tween()
	tw.tween_property(rig, "rotation_degrees", Vector3(18, 0, 35), 0.25)
	tw.tween_property(cell, "position", Vector3(-0.08, -0.25, 0.05), 0.3)
	tw.tween_property(cell, "position", Vector3.ZERO, 0.35).set_trans(Tween.TRANS_BACK)
	tw.tween_property(rig, "rotation_degrees", Vector3.ZERO, 0.25)
	tw.tween_callback(func():
		ammo = 12
		reloading = false)

func _process(delta: float) -> void:
	t += delta
	if PlatformAR.is_real_ar():
		PlatformAR.start_camera()  # az engedély megadása aszinkron
		var frame: Dictionary = PlatformAR.get_camera_frame()
		if frame.get("texture") != null:
			feed.texture = frame.texture
		var pose: Dictionary = PlatformAR.get_device_pose()
		if pose.get("valid", false):
			var q = pose.rotation
			var p = pose.position
			cam.quaternion = Quaternion(q[0], q[1], q[2], q[3]).normalized()
			cam.position = Vector3(p[0], p[1], p[2])
	info.text = "MATCH" if duel else "DRONES DOWN  %d" % score
	if feed.texture == null:
		info.text += "\nNO CAMERA FEED  [%s / %s]" % [PlatformAR.backend_name(), PlatformAR.tracking_state_name()]
	if time_left > 0.0 and armed and (not duel or space.ready):
		time_left = maxf(0.0, time_left - delta)
	if time_left >= 0.0:
		info.text += "\n%s\n%s" % ["TIME UP" if time_left == 0.0 else "TIME %d" % ceili(time_left), rivals]
	if duel and not space.ready:
		info.text += ("\nSTAND WHERE YOU WANT THE START SPOT, FACE A WALL, PRESS FIRE\nThen mark the spot and step away." if is_host else ("\nWAIT: the host is setting the start spot" if waiting else "\nGO TO THE HOST'S SPOT, FACE THE SAME WALL, PRESS FIRE"))
	elif duel:
		send_in -= delta
		if send_in <= 0.0 and PlatformAR.get_device_pose().get("valid", false):
			send_in = 0.1
			posed.emit(space.to_shared(cam.position))
	if note != "":
		info.text += "\n" + note
	count.text = "RELOADING" if reloading else "%d / 12" % ammo
	for d in drones:
		var ph: float = d.get_meta("phase")
		d.position = d.get_meta("home") + Vector3(sin(t * 0.8 + ph) * 0.6, sin(t * 2.1 + ph) * 0.12, cos(t * 0.6 + ph) * 0.3)
		d.look_at(cam.position, Vector3.UP, true)
	kick = move_toward(kick, 0.0, delta * 6.0)
	rig.position = Vector3(0.09, -0.09 + sin(t * 1.8) * 0.004, -0.46 + kick * 0.05)

func _person_centered() -> bool:
	if feed.texture == null or not VisionService.is_available():
		return false
	var size_px := feed.texture.get_size()
	for track in VisionService.process_frame(PlatformAR.get_camera_frame()):
		var b: Rect2 = track.get("bbox", Rect2())
		var center := Vector2(0.5, 0.5) if b.size.x <= 1.5 else size_px / 2.0
		if b.has_point(center):
			return true
	return false
