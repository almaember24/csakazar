class_name HitValidator
extends RefCounted
## Client-side pre-checks that mirror the server rules. The server is always
## authoritative for online matches.

static func can_fire(weapon: Dictionary, ammo: int, cooldown_left: float, reloading: bool, alive: bool, now: float) -> Dictionary:
	if not alive:
		return {"ok": false, "reason": "dead"}
	if reloading:
		return {"ok": false, "reason": "reloading"}
	if ammo <= 0:
		return {"ok": false, "reason": "empty"}
	if cooldown_left > 0.0:
		return {"ok": false, "reason": "cooldown", "remaining": cooldown_left}
	return {"ok": true, "reason": "", "cooldown": float(weapon.get("cooldown", 0.2))}


static func validate_shot(shot: Dictionary, server_time: float) -> Dictionary:
	## Shot: {weapon_id, target_id, client_time, origin, aim, target_pos}
	var weapon_id := str(shot.get("weapon_id", ""))
	if not WeaponDB.has_weapon(weapon_id):
		return {"valid": false, "reason": "unknown_weapon"}
	var weapon := WeaponDB.get_weapon(weapon_id)
	var weapon_used := str(shot.get("weapon_used", weapon_id))
	if weapon_used != weapon_id:
		return {"valid": false, "reason": "weapon_mismatch"}
	if shot.has("origin") and shot.has("target_pos"):
		var origin: Vector3 = shot["origin"]
		var target: Vector3 = shot["target_pos"]
		var distance := origin.distance_to(target)
		if distance > float(weapon["max_range"]) + 0.5:
			return {"valid": false, "reason": "out_of_range"}
	return {"valid": true, "reason": ""}


static func compute_damage(weapon_id: String, multiplier: float = 1.0) -> Dictionary:
	var weapon := WeaponDB.get_weapon(weapon_id)
	return {
		"damage": float(weapon["damage"]) * multiplier,
		"shield_damage": float(weapon["shield_damage"]) * multiplier,
	}
