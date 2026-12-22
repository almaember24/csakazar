extends SceneTree
var t := 0.0
var step := 0
var a
var b
func _initialize():
	var L = load("res://scripts/ui/LobbyScreen.gd")
	a = L.new(); b = L.new()
	for l in [a, b]:
		l.s.base_url = "http://127.0.0.1:8787"
		l.s.link.ice = {}
		root.add_child(l)
func _process(d):
	t += d
	if step == 0 and t > 0.5:
		a.is_host = true; a.s.create_room(); step = 1
	elif step == 1 and a.code_label.text.length() == 10:
		b._show_room(a.code_label.text); b.s.join_room(a.code_label.text); step = 2
	elif step == 2 and a.players.size() == 2 and b.host_id != "":
		b._toggle_ready(); step = 3
	elif step == 3 and a.players.values().count(true) == 1:
		a.start_match(); step = 4
	elif step == 4 and a.game and b.game:
		assert(b.game.waiting)
		a.game.calibrated.emit()
		b.game.posed.emit(Vector3(1, 0, -3)); a.game.posed.emit(Vector3.ZERO)
		b.game.scored.emit(3); a.game.scored.emit(2); b.game.tagged.emit("host"); step = 5
	elif step == 5 and not b.game.waiting and a.game.rivals.contains("HP 75") and a.game.space.others.size() == 1 and b.game.space.others.has("host") and b.game.rivals.contains("HP 75"):
		print("DUEL_RESULT PASS"); quit()
	if t > 25:
		print("DUEL_RESULT FAIL step=", step); quit()
	return false
