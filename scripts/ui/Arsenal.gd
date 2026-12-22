extends Control
signal back_pressed

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.material = UIStyle.backdrop()
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var col := VBoxContainer.new()
	col.position = Vector2(64, 48)
	col.custom_minimum_size.x = 520
	col.add_theme_constant_override("separation", 14)
	add_child(col)
	col.add_child(UIStyle.label("ARSENAL", 40, UIStyle.WHITE))
	for item in [["BLASTER PISTOL  -  EQUIPPED", false], ["RIFLE  -  COMING SOON", true], ["SHOTGUN  -  COMING SOON", true], ["PRECISION  -  COMING SOON", true], ["BACK", false]]:
		var b := Button.new()
		b.text = item[0]
		b.disabled = item[1]
		b.custom_minimum_size.y = 84
		b.add_theme_font_size_override("font_size", 30)
		col.add_child(b)
		if item[0] == "BACK":
			b.pressed.connect(func(): back_pressed.emit())
