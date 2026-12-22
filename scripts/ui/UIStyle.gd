class_name UIStyle
extends RefCounted
## Dark monochrome UI kit. Black background, white type, subtle red/blue accents.

const BG := Color(0.035, 0.032, 0.03)
const BG_PANEL := Color(0.09, 0.082, 0.075, 0.82)
const BG_PANEL_LIGHT := Color(0.16, 0.14, 0.12, 0.95)
const WHITE := Color(0.93, 0.9, 0.86)
const MUTED := Color(0.6, 0.56, 0.51)
const DIM := Color(0.36, 0.33, 0.3)
const RED := Color(1.0, 0.18, 0.22)
const BLUE := Color(0.91, 0.63, 0.35)
const GREEN := Color(0.66, 0.7, 0.55)
const AMBER := Color(1.0, 0.72, 0.2)


static func stylebox(bg: Color, border: Color = Color(1, 1, 1, 0.08), radius: int = 16, border_width: int = 1, pad: int = 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(pad)
	return sb


static func label(text: String, size: int = 18, color: Color = WHITE, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


static func title(text: String, size: int = 40) -> Label:
	var l := label(text, size, WHITE)
	return l


static func button(text: String, accent: Color = WHITE, min_height: int = 58) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", accent)
	b.add_theme_color_override("font_focus_color", WHITE)
	b.add_theme_color_override("font_disabled_color", DIM)
	b.add_theme_stylebox_override("normal", stylebox(BG_PANEL, Color(accent.r, accent.g, accent.b, 0.28), 16, 1, 16))
	b.add_theme_stylebox_override("hover", stylebox(BG_PANEL_LIGHT, Color(accent.r, accent.g, accent.b, 0.85), 16, 1, 16))
	b.add_theme_stylebox_override("pressed", stylebox(Color(accent.r * 0.25, accent.g * 0.25, accent.b * 0.25, 1.0), accent, 16, 2, 16))
	b.add_theme_stylebox_override("disabled", stylebox(Color(0.03, 0.03, 0.035), Color(1, 1, 1, 0.05), 16, 1, 16))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.button_down.connect(func(): _squash(b, 0.96))
	b.button_up.connect(func(): _squash(b, 1.0))
	return b


static func small_button(text: String, accent: Color = WHITE) -> Button:
	var b := button(text, accent, 44)
	b.add_theme_font_size_override("font_size", 16)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b


static func panel(accent: Color = Color(1, 1, 1, 0.08), pad: int = 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", stylebox(BG_PANEL, accent, 20, 1, pad))
	return p


static func vbox(sep: int = 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func spacer(height: float = 12.0, expand: bool = false) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, height)
	if expand:
		s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return s


static func margin(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", left)
	m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_right", right)
	m.add_theme_constant_override("margin_bottom", bottom)
	return m


static func progress_bar(color: Color, height: int = 14) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	bar.add_theme_stylebox_override("background", stylebox(Color(0.1, 0.1, 0.12), Color(1, 1, 1, 0.06), 3, 1, 0))
	bar.add_theme_stylebox_override("fill", stylebox(color, color, 3, 0, 0))
	return bar


static func line(color: Color = Color(1, 1, 1, 0.08)) -> ColorRect:
	var c := ColorRect.new()
	c.color = color
	c.custom_minimum_size = Vector2(0, 1)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func chip(text: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", stylebox(Color(color.r, color.g, color.b, 0.14), Color(color.r, color.g, color.b, 0.7), 4, 1, 8))
	var l := label(text, 14, color, HORIZONTAL_ALIGNMENT_CENTER)
	p.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p


static func _squash(c: Control, to: float) -> void:
	if not c.is_inside_tree():
		return
	c.pivot_offset = c.size / 2.0
	c.create_tween().tween_property(c, "scale", Vector2(to, to), 0.09).set_trans(Tween.TRANS_QUAD)


static func backdrop() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/materials/menu_bg.gdshader")
	return m


static func game_theme() -> Theme:
	var th := Theme.new()
	th.default_font = load("res://assets/fonts/Rajdhani-SemiBold.ttf")
	th.default_font_size = 20
	var accent := BLUE
	for type in ["Button", "OptionButton"]:
		th.set_stylebox("normal", type, stylebox(BG_PANEL, Color(accent, 0.4), 10, 1, 12))
		th.set_stylebox("hover", type, stylebox(BG_PANEL_LIGHT, accent, 10, 2, 12))
		th.set_stylebox("pressed", type, stylebox(Color(0.3, 0.2, 0.11), accent, 10, 2, 12))
	th.set_stylebox("normal", "LineEdit", stylebox(BG, Color(accent, 0.5), 10, 1, 12))
	th.set_stylebox("panel", "PanelContainer", stylebox(BG_PANEL, Color(accent, 0.2), 12, 1, 16))
	th.set_stylebox("background", "ProgressBar", stylebox(Color(1, 1, 1, 0.07), Color(accent, 0.25), 0, 1, 0))
	th.set_stylebox("fill", "ProgressBar", stylebox(accent, accent, 0, 0, 0))
	th.set_stylebox("slider", "HSlider", stylebox(Color(1, 1, 1, 0.1), Color(accent, 0.3), 0, 1, 4))
	th.set_stylebox("grabber_area", "HSlider", stylebox(accent, accent, 0, 0, 4))
	return th
