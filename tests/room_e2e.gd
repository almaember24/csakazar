extends SceneTree
var got := {}
var t := 0.0
func _initialize():
	var S = load("res://scripts/multiplayer/RoomSession.gd")
	var host = S.new(); var guest = S.new()
	for s in [host, guest]:
		s.base_url = "http://127.0.0.1:8787"
		root.add_child(s)
		s.link.ice = {}
		s.failed.connect(func(r): print("fail: ", r))
		s.link.peer_open.connect(func(i): s.link.send(i, {"from": str(s.get_instance_id())}))
		s.link.message.connect(func(_i, d): got[d.from] = true)
	host.room_created.connect(func(c):
		await create_timer(1.0).timeout
		guest.join_room(c))
	host.create_room.call_deferred()
func _process(d):
	t += d
	if got.size() == 2 or t > 20:
		print("E2E_RESULT ", "PASS" if got.size() == 2 else "FAIL")
		quit()
	return false
