class_name PersonTracker
extends RefCounted
## Multi-frame person tracker.
## - Temporary tracking IDs
## - Exponential position smoothing
## - Duplicate suppression (IoU)
## - Occlusion handling (keep track alive for a short time)
## - Reacquisition by predicted position
## - Confidence filtering
## - Participant binding: DETECTED_HUMAN -> REGISTERED_PLAYER -> ACTIVE_CONSENTED

var min_confidence: float = 0.35
var iou_match_threshold: float = 0.25
var iou_duplicate_threshold: float = 0.65
var max_missed_frames: int = 12
var smoothing_alpha: float = 0.55
var center_gate: float = 0.22

var _next_id: int = 1
var _tracks: Dictionary = {}        # track_id -> track dict
var _participants: Dictionary = {}  # player_id -> {track_id, consented, active}
var frame_index: int = 0


func reset() -> void:
	_next_id = 1
	_tracks.clear()
	_participants.clear()
	frame_index = 0


func update(detections: Array, dt: float = 0.05) -> Array:
	## detections: [{bbox: Rect2(normalized), confidence, keypoints: Array}]
	frame_index += 1
	var filtered: Array = []
	for det in detections:
		if typeof(det) != TYPE_DICTIONARY:
			continue
		var conf := float(det.get("confidence", 0.0))
		if conf < min_confidence:
			continue
		if not det.has("bbox"):
			continue
		filtered.append(det)

	# Duplicate suppression on incoming detections: keep the strongest box.
	filtered = _suppress_duplicates(filtered)

	var matched_track_ids: Dictionary = {}
	var used_track_ids: Dictionary = {}

	for det in filtered:
		var bbox: Rect2 = det["bbox"]
		var best_id := -1
		var best_score := 0.0
		for id in _tracks.keys():
			if used_track_ids.has(id):
				continue
			var track: Dictionary = _tracks[id]
			var predicted: Rect2 = _predict_bbox(track)
			var score := _match_score(predicted, bbox)
			if score > best_score:
				best_score = score
				best_id = id
		if best_id != -1 and best_score >= _gate_for(best_id):
			used_track_ids[best_id] = true
			matched_track_ids[best_id] = det
			_update_track(best_id, det, dt)
		else:
			var new_id := _next_id
			_next_id += 1
			used_track_ids[new_id] = true
			_tracks[new_id] = _create_track(new_id, det)
			matched_track_ids[new_id] = det

	# Age unmatched tracks.
	for id in _tracks.keys():
		if not used_track_ids.has(id):
			var track: Dictionary = _tracks[id]
			track["misses"] = int(track["misses"]) + 1
			track["occluded"] = true
			if int(track["misses"]) > max_missed_frames:
				_tracks.erase(id)
				_unbind_track(id)

	# Duplicate suppression on tracks with the same participant binding is not
	# needed: binding happens by player_id and rebinds the track.
	return get_tracks()


func _gate_for(track_id: int) -> float:
	var track: Dictionary = _tracks[track_id]
	if int(track["misses"]) > 0:
		return 0.15  # reacquisition uses a looser gate near the prediction
	return iou_match_threshold


func _suppress_duplicates(detections: Array) -> Array:
	var sorted := detections.duplicate()
	sorted.sort_custom(func(a, b): return float(a["confidence"]) > float(b["confidence"]))
	var kept: Array = []
	for det in sorted:
		var dup := false
		for k in kept:
			if _iou(det["bbox"], k["bbox"]) >= iou_duplicate_threshold:
				dup = true
				break
		if not dup:
			kept.append(det)
	return kept


func _create_track(id: int, det: Dictionary) -> Dictionary:
	var bbox: Rect2 = det["bbox"]
	var keypoints: Array = det.get("keypoints", [])
	var cls := BodyPartModel.classify(keypoints)
	return {
		"track_id": id,
		"bbox": bbox,
		"raw_bbox": bbox,
		"confidence": float(det.get("confidence", 0.0)),
		"keypoints": keypoints,
		"parts": cls["parts"],
		"full_body": cls["full_body"],
		"partial_body": cls["partial_body"],
		"visible_keypoints": cls["visible_keypoints"],
		"confidence_factor": cls["confidence_factor"],
		"hits": 1,
		"misses": 0,
		"occluded": false,
		"age": 1,
		"velocity": Vector2.ZERO,
		"first_seen": frame_index,
		"last_seen": frame_index,
		"state": AtlasConstants.TargetState.DETECTED_HUMAN,
		"player_id": "",
		"player_name": "",
		"team": AtlasConstants.Team.NONE,
	}


func _update_track(id: int, det: Dictionary, dt: float) -> void:
	var track: Dictionary = _tracks[id]
	var new_bbox: Rect2 = det["bbox"]
	var old_center: Vector2 = track["bbox"].get_center()
	var alpha := clampf(smoothing_alpha + (0.25 if int(track["misses"]) > 0 else 0.0), 0.1, 0.95)
	# Snap quickly when the target was occluded or jumped.
	if _iou(track["bbox"], new_bbox) < 0.05:
		alpha = 0.9
	var smoothed: Rect2 = Rect2(
		track["bbox"].position.lerp(new_bbox.position, alpha),
		track["bbox"].size.lerp(new_bbox.size, alpha)
	)
	track["raw_bbox"] = new_bbox
	track["bbox"] = smoothed
	var new_center: Vector2 = smoothed.get_center()
	if dt > 0.0:
		var instant_velocity: Vector2 = (new_center - old_center) / dt
		track["velocity"] = Vector2(track["velocity"]).lerp(instant_velocity, 0.4)
	track["confidence"] = float(track["confidence"]) * 0.4 + float(det.get("confidence", 0.0)) * 0.6
	if det.has("keypoints"):
		track["keypoints"] = det["keypoints"]
		var cls := BodyPartModel.classify(det["keypoints"])
		track["parts"] = cls["parts"]
		track["full_body"] = cls["full_body"]
		track["partial_body"] = cls["partial_body"]
		track["visible_keypoints"] = cls["visible_keypoints"]
		track["confidence_factor"] = cls["confidence_factor"]
	track["hits"] = int(track["hits"]) + 1
	track["misses"] = 0
	track["occluded"] = false
	track["age"] = int(track["age"]) + 1
	track["last_seen"] = frame_index


func _predict_bbox(track: Dictionary) -> Rect2:
	var bbox: Rect2 = track["bbox"]
	var predicted_pos: Vector2 = bbox.position + Vector2(track["velocity"]) * 0.05 * float(int(track["misses"]) + 1)
	return Rect2(predicted_pos, bbox.size)


static func _iou(a: Rect2, b: Rect2) -> float:
	var inter := a.intersection(b)
	if inter.size.x <= 0.0 or inter.size.y <= 0.0:
		return 0.0
	var inter_area := inter.size.x * inter.size.y
	var union_area := a.size.x * a.size.y + b.size.x * b.size.y - inter_area
	if union_area <= 0.0:
		return 0.0
	return inter_area / union_area


func _match_score(predicted: Rect2, bbox: Rect2) -> float:
	var iou := _iou(predicted, bbox)
	var dist: float = predicted.get_center().distance_to(bbox.get_center())
	var gate: float = maxf(center_gate, minf(predicted.size.x, predicted.size.y) * 1.5)
	var proximity := clampf(1.0 - dist / gate, 0.0, 1.0) * 0.3
	return iou + proximity


# --- Participant binding -----------------------------------------------------

func bind_participant(track_id: int, player_id: String, consented: bool, active: bool = true, player_name: String = "", team: int = AtlasConstants.Team.NONE) -> bool:
	## Binds a temporary tracking ID to a registered, consenting match participant.
	## A track can only become ACTIVE_CONSENTED through this function.
	if not _tracks.has(track_id):
		return false
	if not consented or not active or player_id == "":
		return false
	# One track per participant. If the participant was already bound to another
	# track (reacquisition), move the binding to the strongest track.
	for old_id in _tracks.keys():
		var other: Dictionary = _tracks[old_id]
		if old_id != track_id and str(other["player_id"]) == player_id and int(other["state"]) == AtlasConstants.TargetState.ACTIVE_CONSENTED:
			if float(_tracks[track_id]["confidence"]) >= float(other["confidence"]) or int(other["misses"]) > 0:
				other["player_id"] = ""
				other["player_name"] = ""
				other["team"] = AtlasConstants.Team.NONE
				other["state"] = AtlasConstants.TargetState.DETECTED_HUMAN
			else:
				return false
	_participants[player_id] = {"track_id": track_id, "consented": consented, "active": active}
	var track: Dictionary = _tracks[track_id]
	track["player_id"] = player_id
	track["player_name"] = player_name
	track["team"] = team
	track["state"] = AtlasConstants.TargetState.ACTIVE_CONSENTED
	return true


func bind_nearest_to_player(player_id: String, player_name: String, team: int, consented: bool, active: bool = true) -> int:
	## Binds an unbound track to a participant. Uses the strongest unbound track.
	if not consented or not active or player_id == "":
		return -1
	for id in _tracks.keys():
		var t: Dictionary = _tracks[id]
		if str(t["player_id"]) == player_id and int(t["state"]) == AtlasConstants.TargetState.ACTIVE_CONSENTED:
			return id
	var best_id := -1
	var best_score := -1.0
	for id in _tracks.keys():
		var t: Dictionary = _tracks[id]
		if str(t["player_id"]) == "" and not bool(t["occluded"]) and int(t["misses"]) == 0:
			var score := float(t["confidence"]) * float(t["confidence_factor"])
			if score > best_score:
				best_score = score
				best_id = id
	if best_id != -1 and best_score >= min_confidence:
		bind_participant(best_id, player_id, consented, active, player_name, team)
		return best_id
	return -1


func set_participant_consent(player_id: String, consented: bool) -> void:
	if _participants.has(player_id):
		_participants[player_id]["consented"] = consented
		if not consented:
			_unbind_player(player_id)


func participant_left(player_id: String) -> void:
	_unbind_player(player_id)


func _unbind_player(player_id: String) -> void:
	_participants.erase(player_id)
	for id in _tracks.keys():
		var t: Dictionary = _tracks[id]
		if str(t["player_id"]) == player_id:
			t["player_id"] = ""
			t["player_name"] = ""
			t["team"] = AtlasConstants.Team.NONE
			t["state"] = AtlasConstants.TargetState.DETECTED_HUMAN if int(t["misses"]) == 0 else AtlasConstants.TargetState.DETECTED_HUMAN


func _unbind_track(track_id: int) -> void:
	for player_id in _participants.keys():
		if int(_participants[player_id]["track_id"]) == track_id:
			_participants.erase(player_id)


func bind_player_by_track(track_id: int, player_id: String, player_name: String, team: int, consented: bool, active: bool = true) -> bool:
	return bind_participant(track_id, player_id, consented, active, player_name, team)


func get_tracks() -> Array:
	var out: Array = []
	for id in _tracks.keys():
		out.append(_tracks[id])
	return out


func get_track(track_id: int) -> Variant:
	return _tracks.get(track_id, null)


func get_active_targets() -> Array:
	var out: Array = []
	for id in _tracks.keys():
		var t: Dictionary = _tracks[id]
		if int(t["state"]) == AtlasConstants.TargetState.ACTIVE_CONSENTED and not bool(t["occluded"]):
			out.append(t)
	return out


func get_tracking_ids() -> Array:
	var ids: Array = []
	for id in _tracks.keys():
		ids.append(id)
	return ids


func active_target_count() -> int:
	return get_active_targets().size()
