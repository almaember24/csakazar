extends SceneTree
func _initialize():
	var S = load("res://scripts/combat/SharedSpace.gd")
	var me = S.new(); var you = S.new()
	# ugyanaz a fizikai start pont és irány, de eltérő saját AR-koordináták
	me.calibrate(Vector3(2, 0, 1), 0.7)
	you.calibrate(Vector3(-4, 0.2, 5), -2.1)
	var target := Vector3(1, 0, -4)   # közös rendszerben
	var mine: Vector3 = target.rotated(Vector3.UP, -2.1) + you.origin
	me.others["you"] = {"pos": you.to_shared(mine), "at": 1000}
	var aim: Vector3 = (target + Vector3(0, -0.2, 0)).normalized()
	var ok: bool = me.ray_hit(Vector3.ZERO, aim, 1100) == "you" and me.ray_hit(Vector3.ZERO, Vector3.FORWARD, 1100) == "" and me.ray_hit(Vector3.ZERO, aim, 5000) == ""
	print("SPACE_RESULT ", "PASS" if ok else "FAIL")
	quit()
