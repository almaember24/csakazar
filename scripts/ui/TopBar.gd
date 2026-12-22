class_name TopBar
extends PanelContainer
## Top bar used by all menu screens: back button, title, optional right text.

signal back_pressed

var _title_label: Label
var _right_label: Label


func _init(title_text: String = "", right_text: String = "") -> void:
	_title_label = UIStyle.label(title_text, 22, UIStyle.WHITE)
	_right_label = UIStyle.label(right_text, 14, UIStyle.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)


func _ready() -> void:
	add_theme_stylebox_override("panel", UIStyle.stylebox(UIStyle.BG, Color(1, 1, 1, 0.06), 0, 0, 10))
	var row := UIStyle.hbox(14)
	add_child(row)
	var back := UIStyle.small_button("‹  BACK", UIStyle.WHITE)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(func():
		Sound.play_ui("ui_back")
		back_pressed.emit()
	)
	row.add_child(back)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_title_label)
	_right_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_right_label)


func set_title(text: String) -> void:
	_title_label.text = text


func set_right(text: String) -> void:
	_right_label.text = text
