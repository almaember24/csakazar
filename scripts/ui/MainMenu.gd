extends Control
## Landscape-first ATLAS AR command deck. Sparse tactical layout with clear hierarchy.

signal navigate(screen: String)

var _status_label: Label
var _buttons: Array = []

func _ready() -> void:
    set_anchors_preset(Control.PRESET_FULL_RECT)
    _build()
    PlatformAR.ar_initialized.connect(func(_r): _refresh_status())
    SettingsStore.settings_changed.connect(_refresh_status)
    _refresh_status.call_deferred()

func _build() -> void:
    var bg := ColorRect.new()
    bg.material = UIStyle.backdrop()
    bg.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(bg)

    var margin := UIStyle.margin(42, 26, 42, 24)
    margin.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(margin)

    var shell := UIStyle.vbox(16)
    margin.add_child(shell)

    var top := UIStyle.hbox(12)
    top.custom_minimum_size.y = 34
    shell.add_child(top)
    var mark := UIStyle.label("A / R     FIELD SYSTEMS", 13, UIStyle.MUTED)
    mark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    top.add_child(mark)
    top.add_child(UIStyle.chip("BUILD  " + AtlasConstants.GAME_VERSION, UIStyle.GREEN))
    top.add_child(UIStyle.chip("MOBILE  /  LANDSCAPE", UIStyle.MUTED))

    shell.add_child(UIStyle.line(Color(0.55, 0.78, 0.82, 0.15)))

    var content := UIStyle.hbox(34)
    content.size_flags_vertical = Control.SIZE_EXPAND_FILL
    shell.add_child(content)

    # Left identity/status rail.
    var identity := UIStyle.vbox(12)
    identity.custom_minimum_size.x = 390
    identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    identity.size_flags_vertical = Control.SIZE_EXPAND_FILL
    content.add_child(identity)
    identity.add_child(UIStyle.spacer(8))
    identity.add_child(UIStyle.label("AUGMENTED REALITY  /  MULTIPLAYER", 12, UIStyle.GREEN))
    var logo := UIStyle.title("ATLAS", 76)
    logo.add_theme_color_override("font_color", UIStyle.WHITE)
    identity.add_child(logo)
    var sub := UIStyle.title("AR", 76)
    sub.add_theme_color_override("font_color", UIStyle.GREEN)
    identity.add_child(sub)
    identity.add_child(UIStyle.label("TACTICAL PLAY. REAL SPACE.", 16, UIStyle.MUTED))
    identity.add_child(UIStyle.spacer(12, true))

    var status_card := UIStyle.panel(Color(0.3, 1.0, 0.55, 0.22), 16)
    identity.add_child(status_card)
    var status_col := UIStyle.vbox(7)
    status_card.add_child(status_col)
    status_col.add_child(UIStyle.label("SYSTEM STATUS", 11, UIStyle.DIM))
    _status_label = UIStyle.label("CHECKING DEVICE…", 15, UIStyle.GREEN)
    _status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status_col.add_child(_status_label)
    status_col.add_child(UIStyle.label("PLAYER  /  " + str(ProfileStore.profile["name"]).to_upper(), 12, UIStyle.MUTED))

    # Right navigation deck.
    var nav_wrap := UIStyle.vbox(12)
    nav_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    nav_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
    content.add_child(nav_wrap)
    var nav_head := UIStyle.hbox(8)
    nav_wrap.add_child(nav_head)
    var nav_title := UIStyle.label("MISSION CONTROL", 13, UIStyle.MUTED)
    nav_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    nav_head.add_child(nav_title)
    nav_head.add_child(UIStyle.label("SELECT MODULE  →", 11, UIStyle.DIM))

    var grid := GridContainer.new()
    grid.columns = 2
    grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
    grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    grid.add_theme_constant_override("h_separation", 12)
    grid.add_theme_constant_override("v_separation", 12)
    nav_wrap.add_child(grid)
    _add_tile(grid, "01", "QUICK PLAY", "Find a live match", UIStyle.BLUE, "play", true)
    _add_tile(grid, "02", "MULTIPLAYER", "Create or join a room", UIStyle.GREEN, "multiplayer")
    _add_tile(grid, "03", "PRACTICE RANGE", "Train with AR drones", UIStyle.GREEN, "practice")
    _add_tile(grid, "04", "LOADOUT", "Weapons and equipment", UIStyle.AMBER, "loadout")
    _add_tile(grid, "05", "OPERATOR", "Profile and statistics", UIStyle.WHITE, "profile")
    _add_tile(grid, "06", "SETTINGS", "Controls and system", UIStyle.MUTED, "settings")

    shell.add_child(UIStyle.line(Color(1, 1, 1, 0.08)))
    var footer := UIStyle.hbox(8)
    shell.add_child(footer)
    var foot_left := UIStyle.label("ATLAS NETWORK  /  SECURE SESSION", 10, UIStyle.DIM)
    foot_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    footer.add_child(foot_left)
    footer.add_child(UIStyle.label("GUEST OPERATOR  ·  " + str(ProfileStore.profile["player_id"]).substr(0, 8).to_upper(), 10, UIStyle.DIM))

func _add_tile(parent: GridContainer, index: String, title_text: String, description: String, accent: Color, screen: String, primary: bool = false) -> void:
    var b := Button.new()
    b.custom_minimum_size = Vector2(250, 116)
    b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    b.size_flags_vertical = Control.SIZE_EXPAND_FILL
    b.focus_mode = Control.FOCUS_NONE
    b.alignment = HORIZONTAL_ALIGNMENT_LEFT
    b.text = ""
    var base := Color(0.055, 0.07, 0.085, 0.96) if not primary else Color(0.055, 0.13, 0.16, 0.98)
    b.add_theme_stylebox_override("normal", UIStyle.stylebox(base, Color(accent.r, accent.g, accent.b, 0.28), 8, 1, 18))
    b.add_theme_stylebox_override("hover", UIStyle.stylebox(Color(0.09, 0.13, 0.15, 1), accent, 8, 1, 18))
    b.add_theme_stylebox_override("pressed", UIStyle.stylebox(Color(0.08, 0.18, 0.19, 1), accent, 8, 2, 18))
    b.add_theme_color_override("font_color", UIStyle.WHITE)
    var box := UIStyle.vbox(5)
    box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    box.add_theme_constant_override("separation", 5)
    b.add_child(box)
    var top := UIStyle.hbox(8)
    box.add_child(top)
    var num := UIStyle.label(index, 11, accent)
    num.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    top.add_child(num)
    top.add_child(UIStyle.label("↗", 14, UIStyle.DIM))
    box.add_child(UIStyle.label(title_text, 19, UIStyle.WHITE))
    var desc := UIStyle.label(description, 12, UIStyle.MUTED)
    box.add_child(desc)
    b.pressed.connect(func():
        Sound.play_ui("ui_click")
        navigate.emit(screen)
    )
    parent.add_child(b)
    _buttons.append(b)

func _refresh_status() -> void:
    if _status_label == null:
        return
    var info := PlatformAR.get_platform_info()
    var ar_state := "AR TRACKING READY" if PlatformAR.is_real_ar() else "AR UNAVAILABLE  /  PRACTICE FALLBACK"
    var backend := str(info.get("backend", "none"))
    var color := UIStyle.GREEN if PlatformAR.is_real_ar() else UIStyle.AMBER
    _status_label.text = "%s\n%s" % [ar_state, backend.to_upper()]
    _status_label.add_theme_color_override("font_color", color)
