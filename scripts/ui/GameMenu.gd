extends Control
## Játékszerű főmenü: élő 3D fegyver + döntött menüsorok.
signal navigate(target: String)
var gun := Node3D.new()
var t := 0.0

func _scene() -> void:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(box)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	box.add_child(vp)
	var cam := Camera3D.new()
	cam.position = Vector3(-1.35, 0.15, 5.2)
	cam.fov = 45
	vp.add_child(cam)
	for l in [[Vector3(-40, -35, 0), Color("fff1e0"), 1.4], [Vector3(-5, 130, 0), Color("ff9a4d"), 2.2], [Vector3(15, -110, 0), Color("7d93a8"), 0.9]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = l[0]
		light.light_color = l[1]
		light.light_energy = l[2]
		vp.add_child(light)
	var model: Node3D = load("res://assets/models/menu_gun.glb").instantiate()
	var bounds := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = mi.transform
		var n: Node = mi.get_parent()
		while n != model:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var box3: AABB = xf * mi.get_aabb()
		bounds = box3 if first else bounds.merge(box3)
		first = false
	var k := 3.1 / bounds.get_longest_axis_size()
	var pivot := Node3D.new()
	model.position = -bounds.get_center()
	pivot.add_child(model)
	pivot.scale = Vector3.ONE * k
	if bounds.size.z > bounds.size.x:
		pivot.rotation.y = PI / 2.0
	gun.add_child(pivot)
	vp.add_child(gun)

func _ready() -> void:
	var bg := ColorRect.new()
	bg.material = UIStyle.backdrop()
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	_scene()
	var title := UIStyle.label("ATLAS AR", 30, Color("b8aea2"))
	title.position = Vector2(64, 44)
	add_child(title)
	var credit := UIStyle.label("Blaster model: \"Blade runner 2049 gun\" by Nevhad (Sketchfab), CC BY 4.0", 14, Color("8a8178"))
	credit.position = Vector2(64, 682)
	add_child(credit)
	var y := 190.0
	for item in [["DEPLOY", "multiplayer"], ["TRAINING", "practice"], ["ARSENAL", "loadout"], ["OPERATOR", "profile"], ["SYSTEM", "settings"]]:
		var b := Button.new()
		b.text = item[0]
		b.flat = y != 190.0
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.position = Vector2(64, y)
		b.size = Vector2(420, 84 if y == 190.0 else 68)
		b.add_theme_font_size_override("font_size", 62 if y == 190.0 else 40)
		b.add_theme_color_override("font_color", Color("15120f") if y == 190.0 else Color("d8d0c4"))
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		var plate: StyleBox = StyleBoxEmpty.new()
		if y == 190.0:
			plate = StyleBoxFlat.new()
			plate.bg_color = Color("e8a15a")
			plate.content_margin_left = 18
		for state in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(state, plate)
		b.mouse_entered.connect(func(): create_tween().tween_property(b, "position:x", 92.0, 0.12))
		b.mouse_exited.connect(func(): create_tween().tween_property(b, "position:x", 64.0, 0.12))
		b.button_down.connect(func(): b.position.x = 108.0)
		b.pressed.connect(func(): navigate.emit(item[1]))
		add_child(b)
		y += b.size.y + 10

func _process(d: float) -> void:
	t += d
	gun.rotation = Vector3(0.05, -0.35 + sin(t * 0.3) * 0.22, 0.05)
	gun.position.y = sin(t * 0.8) * 0.025
