extends Control
## Application root. Manages screens, screen orientation, safe area and the
## switch between menus, the practice range and online AR sessions.

const SCREEN_ORIENTATION_MENU := 4   # sensor landscape
const SCREEN_ORIENTATION_GAME := 4   # sensor landscape

var _screen_root: Control
var _current: Control = null
var _current_name: String = ""
var _game: Node = null
var _safety_context: String = ""
var _dialog: Control = null
var _auto_quick_mode: int = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_screen_root = Control.new()
	_screen_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_screen_root)
	GameState.current_screen = "boot"
	if PlatformAR.backend == null:
		PlatformAR._setup_backend()
	get_viewport().size_changed.connect(_fit_screen)
	_fit_screen()
	go("main")


## Phones: pick a readable UI scale per orientation and keep menus clear of
## notches, the home indicator and the on-screen keyboard.
func _fit_screen() -> void:
	if not OS.has_feature("mobile"):
		return
	var win := get_window()
	var wsize := Vector2(win.size)
	if wsize.x <= 0 or wsize.y <= 0:
		return
	var base := Vector2i(480, 854) if wsize.y > wsize.x else Vector2i(1280, 720)
	if win.content_scale_size != base:
		win.content_scale_size = base
	_apply_insets()


func _apply_insets() -> void:
	if not OS.has_feature("mobile") or _screen_root == null:
		return
	var wsize := Vector2(get_window().size)
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var to_ui := get_viewport_rect().size / wsize
	var bottom := maxf(wsize.y - safe.end.y, DisplayServer.virtual_keyboard_get_height())
	_screen_root.offset_left = maxf(safe.position.x, 0) * to_ui.x
	_screen_root.offset_top = maxf(safe.position.y, 0) * to_ui.y
	_screen_root.offset_right = -maxf(wsize.x - safe.end.x, 0) * to_ui.x
	_screen_root.offset_bottom = -maxf(bottom, 0) * to_ui.y


func _process(_delta: float) -> void:
	_apply_insets()


func _set_orientation(game: bool) -> void:
	if OS.get_name() == "Android" or OS.get_name() == "iOS":
		DisplayServer.screen_set_orientation(SCREEN_ORIENTATION_GAME if game else SCREEN_ORIENTATION_MENU)


func _clear_screen() -> void:
	if _current != null and is_instance_valid(_current):
		_current.queue_free()
	_current = null


func _set_screen(screen: Control, name_text: String) -> void:
	_clear_screen()
	_current = screen
	_current_name = name_text
	GameState.current_screen = name_text
	get_window().theme = UIStyle.game_theme()
	_screen_root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.modulate.a = 0.0
	screen.create_tween().tween_property(screen, "modulate:a", 1.0, 0.22)


func go(screen_name: String, args: Dictionary = {}) -> void:
	match screen_name:
		"main":
			_stop_game()
			_set_orientation(false)
			var menu: Control = load("res://scripts/ui/GameMenu.gd").new()
			menu.navigate.connect(_on_menu_navigate)
			_set_screen(menu, "main")
		"play":
			if not _can_start_games():
				return
			if not PlatformAR.is_real_ar():
				_show_ar_required_dialog()
				return
			_set_orientation(false)
			var ms: Control = load("res://scripts/ui/ModeSelectScreen.gd").new()
			ms.back_pressed.connect(func(): go("main"))
			ms.find_match.connect(_on_find_match)
			_set_screen(ms, "play")
		"multiplayer":
			if not _can_start_games():
				return
			_stop_game()
			_set_orientation(false)
			var mp: Control = load("res://scripts/ui/LobbyScreen.gd").new()
			mp.back_pressed.connect(func(): go("main"))
			mp.match_started.connect(_on_match_started)
			mp.open_leaderboard.connect(func(): go("leaderboard"))
			if _auto_quick_mode >= 0:
				var m := _auto_quick_mode
				_auto_quick_mode = -1
				mp.call_deferred("_on_quick_match_with_mode", m)
			_set_screen(mp, "multiplayer")
		"practice":
			if not _can_start_games():
				return
			_start_practice()
		"loadout":
			_set_orientation(false)
			var lo: Control = load("res://scripts/ui/Arsenal.gd").new()
			lo.back_pressed.connect(func(): go("main"))
			_set_screen(lo, "loadout")
		"profile":
			_set_orientation(false)
			var pr: Control = load("res://scripts/ui/ProfileScreen.gd").new()
			pr.back_pressed.connect(func(): go("main"))
			pr.open_leaderboard.connect(func(): go("leaderboard"))
			_set_screen(pr, "profile")
		"settings":
			_set_orientation(false)
			var st: Control = load("res://scripts/ui/SettingsScreen.gd").new()
			st.back_pressed.connect(func(): go("main"))
			_set_screen(st, "settings")
		"leaderboard":
			_set_orientation(false)
			var lb: Control = load("res://scripts/ui/LeaderboardScreen.gd").new()
			lb.back_pressed.connect(func(): go("main"))
			_set_screen(lb, "leaderboard")
		"results":
			_set_orientation(false)
			var rs: Control = load("res://scripts/ui/ResultsScreen.gd").new()
			rs.setup(args.get("summary", {}))
			rs.continue_pressed.connect(func(): go("main"))
			_set_screen(rs, "results")
		"ar_required":
			_set_orientation(false)
			_set_screen(_build_dialog("AR REQUIRED ONLINE", "Online matches use real AR tracking (ARCore on Android, ARKit on iOS) with on-device AI detection of consenting players. This device has no working AR backend, so online combat is not available here.\n\nPractice mode works without AR.", "OK", func(): go("main")), "dialog")


func _can_start_games() -> bool:
	if GameState.safety_accepted and GameState.camera_consent:
		return true
	_safety_context = "multiplayer"
	_show_safety("multiplayer")
	return false


func _show_safety(context: String) -> void:
	_safety_context = context
	_set_orientation(false)
	var sc: Control = load("res://scripts/ui/SafetyScreen.gd").new(context)
	sc.back_pressed.connect(func(): go("main"))
	sc.completed.connect(_on_safety_completed)
	_set_screen(sc, "safety")


func _on_safety_completed() -> void:
	var context := _safety_context
	GameState.set_camera_consent(true)
	if context == "practice":
		_start_practice()
	elif context == "multiplayer":
		_auto_quick_mode = -1
		go("multiplayer")
	elif context == "play":
		go("play")
	else:
		go("main")


func _on_menu_navigate(screen: String) -> void:
	match screen:
		"practice":
			if not (GameState.safety_accepted and GameState.camera_consent):
				_show_safety("practice")
			else:
				_start_practice()
		"play", "multiplayer":
			if not (GameState.safety_accepted and GameState.camera_consent):
				_show_safety(screen)
			else:
				go(screen)
		_:
			go(screen)


func _on_find_match(mode: int) -> void:
	_auto_quick_mode = mode
	GameState.selected_mode = mode
	go("multiplayer")


func _start_practice() -> void:
	_stop_game()
	_set_orientation(true)
	var ar: Control = load("res://scripts/ui/ARDrones.gd").new()
	ar.quit_pressed.connect(func(): go("main"))
	_set_screen(ar, "ar_drones")
	return
	_stop_game()
	_set_orientation(true)
	_clear_screen()
	GameState.selected_mode = AtlasConstants.GameMode.PRACTICE
	PlatformAR.initialize_ar()
	var arena := PracticeArena.new()
	arena.exit_requested.connect(_on_practice_exit)
	_game = arena
	add_child(arena)
	GameState.current_screen = "gameplay_practice"
	_current_name = "gameplay_practice"


func _on_practice_exit(summary: Dictionary) -> void:
	_stop_game()
	if summary.has("kills"):
		ProfileStore.add_local_stats(int(summary.get("kills", 0)), int(summary.get("deaths", 0)), int(summary.get("assists", 0)), bool(summary.get("win", false)))
	GameState.last_match_summary = summary
	go("results", {"summary": summary})


func _on_match_started(match_info: Dictionary) -> void:
	# Free the lobby screen, start the AR session.
	_clear_screen()
	if not PlatformAR.is_real_ar():
		go("ar_required")
		return
	_set_orientation(true)
	GameState.selected_mode = AtlasConstants.mode_from_string(str(match_info.get("mode", "tdm")))
	var session := ARSession.new()
	session.setup(match_info)
	session.match_finished.connect(_on_online_finished)
	session.leave_requested.connect(_on_online_leave)
	_game = session
	add_child(session)
	GameState.current_screen = "gameplay_online"
	_current_name = "gameplay_online"


func _on_online_finished(summary: Dictionary) -> void:
	_stop_game()
	Net.request_profile()
	GameState.last_match_summary = summary
	go("results", {"summary": summary})


func _on_online_leave(reason: String) -> void:
	_stop_game()
	if reason == "user_left":
		go("multiplayer")
	else:
		_show_ar_required_dialog()


func _show_ar_required_dialog() -> void:
	_set_orientation(false)
	_clear_screen_hard()
	_set_screen(_build_dialog("AR REQUIRED ONLINE", "Online matches use real AR tracking with on-device AI detection of consenting players. This device has no working AR backend.\n\nUse PRACTICE mode to play without AR.", "OK", func(): go("main")), "dialog")


func _clear_screen_hard() -> void:
	_clear_screen()


func _stop_game() -> void:
	if _game != null and is_instance_valid(_game):
		_game.queue_free()
	_game = null
	PlatformAR.stop_camera()


func _build_dialog(title_text: String, body: String, button_text: String, callback: Callable) -> Control:
	var root := ColorRect.new()
	root.color = UIStyle.BG
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := UIStyle.panel(Color(UIStyle.AMBER.r, UIStyle.AMBER.g, UIStyle.AMBER.b, 0.6), 24)
	center.add_child(panel)
	var col := UIStyle.vbox(14)
	col.custom_minimum_size = Vector2(360, 0)
	panel.add_child(col)
	col.add_child(UIStyle.label(title_text, 24, UIStyle.AMBER, HORIZONTAL_ALIGNMENT_CENTER))
	var body_lbl := UIStyle.label(body, 16, UIStyle.WHITE)
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.custom_minimum_size = Vector2(340, 0)
	col.add_child(body_lbl)
	var b := UIStyle.button(button_text, UIStyle.WHITE)
	b.pressed.connect(func():
		Sound.play_ui("ui_click")
		callback.call()
	)
	col.add_child(b)
	return root


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_requested()


func _on_back_requested() -> void:
	if _current != null and is_instance_valid(_current):
		if _current.has_method("_on_back"):
			_current.call("_on_back")
			return
		if _current.has_method("_toggle_pause"):
			_current.call("_toggle_pause")
			return
	if _game != null and _current_name.begins_with("gameplay"):
		if _game.has_method("_toggle_pause"):
			_game.call("_toggle_pause")
		return
	if _current_name != "main":
		go("main")
	else:
		get_tree().quit()


func _exit_tree() -> void:
	_stop_game()
