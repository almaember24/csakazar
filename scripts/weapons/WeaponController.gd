class_name WeaponController
extends RefCounted
## Client-side weapon state: ammo, cooldown, reload, spread.
## Used by practice arena and by online matches. Server validates every shot.

const AUTO_RELOAD_DELAY := 2.0

var weapon_id: String = "rifle"
var weapon: Dictionary = {}
var ammo: int = 30
var magazine: int = 30
var cooldown_left: float = 0.0
var reloading: bool = false
var reload_left: float = 0.0
var shots_fired: int = 0
var reloads: int = 0
var _auto_reload_timer: float = 0.0
var _since_last_shot: float = 99.0


func _init(id: String = "rifle") -> void:
	set_weapon(id)


func set_weapon(id: String) -> void:
	weapon_id = id if WeaponDB.has_weapon(id) else WeaponDB.DEFAULT
	weapon = WeaponDB.get_weapon(weapon_id)
	magazine = int(weapon["magazine"])
	ammo = magazine
	cooldown_left = 0.0
	reloading = false
	reload_left = 0.0
	_auto_reload_timer = 0.0
	_since_last_shot = 99.0


func tick(delta: float) -> void:
	if cooldown_left > 0.0:
		cooldown_left = maxf(0.0, cooldown_left - delta)
	if reloading:
		reload_left = maxf(0.0, reload_left - delta)
		if reload_left <= 0.0:
			reloading = false
			ammo = magazine
	_since_last_shot += delta
	if ammo <= 0 and not reloading and _auto_reload_timer >= 0.0 and _since_last_shot > 0.4:
		_auto_reload_timer += delta
		if _auto_reload_timer >= AUTO_RELOAD_DELAY:
			start_reload()


func can_fire(alive: bool = true) -> bool:
	return alive and not reloading and ammo > 0 and cooldown_left <= 0.0


func try_fire(alive: bool = true) -> bool:
	if not can_fire(alive):
		return false
	ammo -= 1
	shots_fired += 1
	cooldown_left = float(weapon["cooldown"])
	_since_last_shot = 0.0
	_auto_reload_timer = 0.0
	return true


func start_reload() -> bool:
	if reloading or ammo == magazine:
		return false
	reloading = true
	reload_left = float(weapon["reload_time"])
	reloads += 1
	_since_last_shot = 0.0
	return true


func reload_progress() -> float:
	var total := float(weapon.get("reload_time", 1.0))
	if total <= 0.0 or not reloading:
		return 0.0
	return clampf(1.0 - reload_left / total, 0.0, 1.0)


func cooldown_fraction() -> float:
	var cd := float(weapon.get("cooldown", 0.2))
	if cd <= 0.0:
		return 0.0
	return clampf(cooldown_left / cd, 0.0, 1.0)


static func spread_direction(base_dir: Vector3, spread_degrees: float) -> Vector3:
	## Applies a random cone spread to a direction vector.
	if spread_degrees <= 0.0:
		return base_dir.normalized()
	var basis := Basis.looking_at(base_dir, Vector3.UP)
	var angle := deg_to_rad(spread_degrees) * sqrt(randf())
	var theta := randf() * TAU
	var offset := Vector3(cos(theta) * tan(angle), sin(theta) * tan(angle), -1.0)
	return (basis * offset).normalized()
