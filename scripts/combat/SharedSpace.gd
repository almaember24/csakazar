extends RefCounted
## Két telefon saját AR-koordinátáit közös rendszerbe forgatja, és sugárral talál.
const RADIUS := 0.45
var origin := Vector3.ZERO
var yaw := 0.0
var ready := false
var others := {}   # id -> {pos, at (ms)}

func calibrate(pos: Vector3, heading: float) -> void:
	origin = pos
	yaw = heading
	ready = true

func to_shared(pos: Vector3) -> Vector3:
	return (pos - origin).rotated(Vector3.UP, -yaw)

func dir_to_shared(dir: Vector3) -> Vector3:
	return dir.rotated(Vector3.UP, -yaw)

## A legközelebbi eltalált játékos, vagy "" (elavult pozícióra sosem lő).
func ray_hit(from: Vector3, dir: Vector3, now: int) -> String:
	var best := ""
	var best_dist := INF
	var flat := Vector2(dir.x, dir.z)
	if flat.length() < 0.1:
		return ""
	for id in others:
		if now - int(others[id].at) > 600:
			continue
		var p: Vector3 = others[id].pos
		var along := Vector2(p.x - from.x, p.z - from.z).dot(flat.normalized())
		if along <= 0.5 or along >= best_dist:
			continue
		var hit := from + dir * (along / flat.length())
		if Vector2(hit.x - p.x, hit.z - p.z).length() <= RADIUS and hit.y > p.y - 1.1 and hit.y < p.y + 0.45:
			best = id
			best_dist = along
	return best
