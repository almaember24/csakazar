extends SceneTree
var got := {}
var t := 0.0
var a
var b
func _initialize():
	var L = load("res://scripts/multiplayer/P2PLink.gd")
	a = L.new(); b = L.new()
	for n in [a, b]:
		n.ice = {}
		root.add_child(n)
	a.outgoing_signal.connect(func(_i, d): b.handle_signal("a", d))
	b.outgoing_signal.connect(func(_i, d): a.handle_signal("b", d))
	a.peer_open.connect(func(i): a.send(i, {"from": "a"}))
	b.peer_open.connect(func(i): b.send(i, {"from": "b"}))
	a.message.connect(func(_i, d): got[d.from] = true)
	b.message.connect(func(_i, d): got[d.from] = true)
	b.add_peer("a", false)
	a.add_peer("b", true)
func _process(d):
	t += d
	if got.size() == 2 or t > 10:
		print("P2P_RESULT ", "PASS" if got.size() == 2 else "FAIL")
		quit()
	return false
