class_name HealthSystem
extends RefCounted
## Health + shield model. Used by the practice arena and validated by the
## server for online matches (backend/src/combat/match.ts mirrors these rules).

const MAX_HEALTH := 100.0
const MAX_SHIELD := 50.0
const SHIELD_REGEN_DELAY := 4.0
const SHIELD_REGEN_RATE := 12.0
const SPAWN_PROTECTION := 2.0

var health: float = MAX_HEALTH
var shield: float = MAX_SHIELD
var alive: bool = true
var spawn_protection: float = SPAWN_PROTECTION
var shield_regen_delay: float = 0.0
var damage_taken: float = 0.0
var last_hit_by: String = ""


func reset() -> void:
	health = MAX_HEALTH
	shield = MAX_SHIELD
	alive = true
	spawn_protection = SPAWN_PROTECTION
	shield_regen_delay = 0.0
	damage_taken = 0.0
	last_hit_by = ""


func tick(delta: float) -> void:
	if not alive:
		return
	if spawn_protection > 0.0:
		spawn_protection = maxf(0.0, spawn_protection - delta)
	if shield_regen_delay > 0.0:
		shield_regen_delay = maxf(0.0, shield_regen_delay - delta)
	elif shield < MAX_SHIELD:
		shield = minf(MAX_SHIELD, shield + SHIELD_REGEN_RATE * delta)


func apply_damage(raw_damage: float, shield_damage: float, attacker_id: String = "", multiplier: float = 1.0) -> Dictionary:
	## Returns {applied, shield_absorbed, health_damage, killed, blocked}.
	if not alive:
		return {"applied": 0.0, "shield_absorbed": 0.0, "health_damage": 0.0, "killed": false, "blocked": true}
	if spawn_protection > 0.0:
		return {"applied": 0.0, "shield_absorbed": 0.0, "health_damage": 0.0, "killed": false, "blocked": true, "reason": "spawn_protection"}
	var dmg := raw_damage * multiplier
	var sdmg := shield_damage * multiplier
	var shield_absorbed := 0.0
	if shield > 0.0:
		shield_absorbed = minf(shield, sdmg)
		shield = maxf(0.0, shield - sdmg)
		var overflow := maxf(0.0, sdmg - shield_absorbed)
		dmg = maxf(0.0, dmg - (sdmg - overflow) * 0.5)
	else:
		dmg *= 1.0
	var health_before := health
	health = maxf(0.0, health - dmg)
	var health_damage := health_before - health
	damage_taken += health_damage
	shield_regen_delay = SHIELD_REGEN_DELAY
	last_hit_by = attacker_id
	var killed := health <= 0.0
	if killed:
		alive = false
	return {
		"applied": dmg,
		"shield_absorbed": shield_absorbed,
		"health_damage": health_damage,
		"killed": killed,
		"blocked": false,
	}


func respawn() -> void:
	health = MAX_HEALTH
	shield = MAX_SHIELD
	alive = true
	spawn_protection = SPAWN_PROTECTION
	shield_regen_delay = 0.0
	last_hit_by = ""


func health_fraction() -> float:
	return health / MAX_HEALTH


func shield_fraction() -> float:
	return shield / MAX_SHIELD
