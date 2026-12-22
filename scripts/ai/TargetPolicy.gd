class_name TargetPolicy
extends RefCounted
## Target rules. A detected human is never a target by itself.

static func can_target(track: Dictionary) -> bool:
	if int(track.get("state", AtlasConstants.TargetState.DETECTED_HUMAN)) != AtlasConstants.TargetState.ACTIVE_CONSENTED:
		return false
	if str(track.get("player_id", "")) == "":
		return false
	if bool(track.get("occluded", false)):
		return false
	return true


static func should_show_indicator(track: Dictionary) -> bool:
	## HUD marker: shown for registered players and active participants.
	return int(track.get("state", AtlasConstants.TargetState.DETECTED_HUMAN)) >= AtlasConstants.TargetState.REGISTERED_PLAYER and str(track.get("player_id", "")) != ""


static func hit_test(normalized_aim: Vector2, track: Dictionary) -> Dictionary:
	## Tests a normalized screen aim point against the hittable zones of a track.
	## Returns {hit: bool, part: int, part_name, kill_zone: bool, distance: float}.
	if not can_target(track):
		return {"hit": false, "part": -1, "part_name": "", "kill_zone": false, "distance": 0.0}
	var zones := BodyPartModel.hit_zones(track.get("keypoints", []))
	var best: Dictionary = {"hit": false, "part": -1, "part_name": "", "kill_zone": false, "distance": 0.0}
	var best_dist := 1e9
	for zone in zones:
		var pos: Vector2 = zone["position"]
		var radius: float = float(zone["radius"])
		var d := normalized_aim.distance_to(pos)
		if d <= radius and d < best_dist:
			best_dist = d
			best = {
				"hit": true,
				"part": int(zone["part"]),
				"part_name": str(zone["name"]),
				"kill_zone": bool(zone["kill_zone"]),
				"distance": d,
			}
	if not bool(best["hit"]):
		# Fallback: inside bounding box counts as a limb hit.
		var bbox: Rect2 = track.get("bbox", Rect2())
		if bbox.has_point(normalized_aim):
			best = {"hit": true, "part": -1, "part_name": "BODY", "kill_zone": false, "distance": 0.0}
	# Aim assist tolerance: near-miss within 0.02 of a zone still counts.
	if not bool(best["hit"]) and best_dist < 1e8:
		for zone in zones:
			var d2: float = normalized_aim.distance_to(zone["position"])
			if d2 <= float(zone["radius"]) + 0.02:
				return {"hit": true, "part": int(zone["part"]), "part_name": str(zone["name"]), "kill_zone": bool(zone["kill_zone"]), "distance": d2}
	return best


static func damage_multiplier(hit: Dictionary) -> float:
	## Head / torso hits do full damage, limbs do reduced damage.
	if not bool(hit.get("hit", false)):
		return 0.0
	if bool(hit.get("kill_zone", false)):
		return 1.0
	return 0.7
