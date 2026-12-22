class_name WeaponDB
extends RefCounted
## Weapon definitions. The same stats exist on the server (backend/src/combat/weapons.ts)
## so the server can validate fire rate, cooldown and damage.

const ORDER := ["rifle", "rapid", "cannon", "precision", "experimental"]

const WEAPONS := {
	"rifle": {
		"id": "rifle",
		"name": "STANDARD LASER RIFLE",
		"short": "RIFLE",
		"description": "Balanced pulse rifle. Reliable at any range.",
		"fire_rate": 5.0,          # shots per second
		"cooldown": 0.2,           # seconds between shots
		"reload_time": 1.6,
		"magazine": 30,
		"damage": 18.0,
		"shield_damage": 14.0,
		"projectile_speed": 140.0,
		"spread": 0.6,             # degrees
		"max_range": 60.0,
		"pellets": 1,
		"color": Color(0.91, 0.63, 0.35),
		"beam_width": 0.03,
		"fire_sound": "laser_rifle",
		"reload_sound": "reload_rifle",
		"hud_style": "rifle",
		"model_shape": "rifle",
	},
	"rapid": {
		"id": "rapid",
		"name": "RAPID-FIRE BLASTER",
		"short": "RAPID",
		"description": "Very fast, low damage per bolt. Short effective range.",
		"fire_rate": 11.0,
		"cooldown": 0.09,
		"reload_time": 1.3,
		"magazine": 45,
		"damage": 9.0,
		"shield_damage": 7.0,
		"projectile_speed": 170.0,
		"spread": 1.8,
		"max_range": 35.0,
		"pellets": 1,
		"color": Color(0.91, 0.63, 0.35),
		"beam_width": 0.022,
		"fire_sound": "laser_rapid",
		"reload_sound": "reload_rapid",
		"hud_style": "rapid",
		"model_shape": "blaster",
	},
	"cannon": {
		"id": "cannon",
		"name": "HEAVY LASER CANNON",
		"short": "CANNON",
		"description": "Slow, heavy bolts. Strips shields fast.",
		"fire_rate": 1.4,
		"cooldown": 0.7,
		"reload_time": 2.4,
		"magazine": 8,
		"damage": 55.0,
		"shield_damage": 45.0,
		"projectile_speed": 90.0,
		"spread": 0.4,
		"max_range": 70.0,
		"pellets": 1,
		"color": Color(0.91, 0.63, 0.35),
		"beam_width": 0.075,
		"fire_sound": "laser_cannon",
		"reload_sound": "reload_cannon",
		"hud_style": "cannon",
		"model_shape": "cannon",
	},
	"precision": {
		"id": "precision",
		"name": "PRECISION LASER RIFLE",
		"short": "PRECISION",
		"description": "Single high-damage beam. Almost no spread. Long range.",
		"fire_rate": 0.9,
		"cooldown": 1.1,
		"reload_time": 2.0,
		"magazine": 6,
		"damage": 85.0,
		"shield_damage": 60.0,
		"projectile_speed": 300.0,
		"spread": 0.05,
		"max_range": 120.0,
		"pellets": 1,
		"color": Color(0.91, 0.63, 0.35),
		"beam_width": 0.018,
		"fire_sound": "laser_precision",
		"reload_sound": "reload_precision",
		"hud_style": "precision",
		"model_shape": "sniper",
	},
	"experimental": {
		"id": "experimental",
		"name": "EXPERIMENTAL ENERGY WEAPON",
		"short": "X-ENERGY",
		"description": "Unstable multi-pellet burst. High risk, high reward.",
		"fire_rate": 3.0,
		"cooldown": 0.33,
		"reload_time": 2.2,
		"magazine": 12,
		"damage": 14.0,
		"shield_damage": 26.0,
		"projectile_speed": 120.0,
		"spread": 2.6,
		"max_range": 45.0,
		"pellets": 3,
		"color": Color(0.91, 0.63, 0.35),
		"beam_width": 0.035,
		"fire_sound": "laser_experimental",
		"reload_sound": "reload_experimental",
		"hud_style": "experimental",
		"model_shape": "experimental",
	},
}

const DEFAULT := "rifle"


static func get_weapon(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS[DEFAULT])


static func has_weapon(id: String) -> bool:
	return WEAPONS.has(id)


static func all_ids() -> Array:
	return ORDER.duplicate()


static func damage_per_second(id: String) -> float:
	var w := get_weapon(id)
	return float(w["damage"]) * float(w["pellets"]) * float(w["fire_rate"])
