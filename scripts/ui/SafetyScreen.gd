extends Control
## Safety briefing and consent screen. Shown before the first match and before
## any camera/AR session. Two separate consents are required:
##  1. safety briefing acceptance, 2. camera gameplay consent.

signal completed
signal back_pressed

var _accept_box: CheckBox
var _camera_box: CheckBox
var _continue_btn: Button
var _context: String = "practice"


func _init(context: String = "practice") -> void:
	_context = context


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.material = UIStyle.backdrop()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := UIStyle.vbox(0)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var top := TopBar.new("SAFETY BRIEFING", "READ CAREFULLY")
	top.back_pressed.connect(func(): back_pressed.emit())
	root.add_child(top)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var margin := UIStyle.margin(20, 16, 20, 16)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	var content := UIStyle.vbox(14)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.custom_minimum_size = Vector2(0, 0)
	margin.add_child(content)

	var card := UIStyle.panel(Color(UIStyle.AMBER.r, UIStyle.AMBER.g, UIStyle.AMBER.b, 0.4), 20)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(card)
	var text_box := UIStyle.vbox(10)
	card.add_child(text_box)
	text_box.add_child(UIStyle.label("PLAY SAFE. STAY AWARE.", 24, UIStyle.AMBER))
	for line in GameState.SAFETY_TEXT.split("\n"):
		if line.strip_edges() == "":
			text_box.add_child(UIStyle.spacer(2))
		elif line.begins_with("ATLAS AR"):
			text_box.add_child(UIStyle.label(line, 16, UIStyle.WHITE))
		else:
			var l := UIStyle.label(line, 16, UIStyle.WHITE)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(320, 0)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			text_box.add_child(l)

	var consent_card := UIStyle.panel(Color(UIStyle.BLUE.r, UIStyle.BLUE.g, UIStyle.BLUE.b, 0.4), 18)
	consent_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(consent_card)
	var consent_box := UIStyle.vbox(12)
	consent_card.add_child(consent_box)

	_accept_box = _make_check("I have read the safety briefing and I accept it.")
	_accept_box.button_pressed = GameState.safety_accepted
	consent_box.add_child(_accept_box)

	_camera_box = _make_check("I consent to camera gameplay for this match. Camera frames are analysed on this device only and are never uploaded or stored. Only consenting registered players can be targeted.")
	_camera_box.button_pressed = GameState.camera_consent
	consent_box.add_child(_camera_box)

	var privacy := UIStyle.label("Privacy: no raw video leaves your phone. No stranger is ever a valid target. You can withdraw consent at any time and stop the camera.", 13, UIStyle.MUTED)
	privacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	privacy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	consent_box.add_child(privacy)

	content.add_child(UIStyle.spacer(8))

	_continue_btn = UIStyle.button("CONTINUE", UIStyle.GREEN, 60)
	_continue_btn.pressed.connect(_on_continue)
	content.add_child(_continue_btn)

	_accept_box.toggled.connect(func(_p): _refresh())
	_camera_box.toggled.connect(func(_p): _refresh())
	_refresh.call_deferred()


func _make_check(text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.custom_minimum_size = Vector2(0, 48)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", 17)
	c.add_theme_color_override("font_color", UIStyle.WHITE)
	c.add_theme_color_override("font_pressed_color", UIStyle.GREEN)
	c.add_theme_color_override("font_hover_color", UIStyle.WHITE)
	return c


func _refresh() -> void:
	if _continue_btn == null:
		return
	_continue_btn.disabled = not (_accept_box.button_pressed and _camera_box.button_pressed)


func _on_continue() -> void:
	if _continue_btn.disabled:
		return
	GameState.accept_safety()
	GameState.set_camera_consent(true)
	Sound.play_ui("ui_confirm")
	completed.emit()


func consent_state() -> Dictionary:
	return {"safety": _accept_box.button_pressed, "camera": _camera_box.button_pressed, "context": _context}
