class_name BodyPartModel
extends RefCounted
## Maps COCO-17 pose keypoints to body parts and partial-body visibility.
## Works for full-body and partially visible people (for example only a head
## and shoulders behind a car, or just legs behind a wall).

enum Part {
	HEAD = 0,
	UPPER_BODY = 1,
	TORSO = 2,
	LEFT_ARM = 3,
	RIGHT_ARM = 4,
	LEFT_HAND = 5,
	RIGHT_HAND = 6,
	LEFT_LEG = 7,
	RIGHT_LEG = 8,
	LEFT_FOOT = 9,
	RIGHT_FOOT = 10,
}

const PART_NAMES := {
	Part.HEAD: "HEAD",
	Part.UPPER_BODY: "UPPER_BODY",
	Part.TORSO: "TORSO",
	Part.LEFT_ARM: "LEFT_ARM",
	Part.RIGHT_ARM: "RIGHT_ARM",
	Part.LEFT_HAND: "LEFT_HAND",
	Part.RIGHT_HAND: "RIGHT_HAND",
	Part.LEFT_LEG: "LEFT_LEG",
	Part.RIGHT_LEG: "RIGHT_LEG",
	Part.LEFT_FOOT: "LEFT_FOOT",
	Part.RIGHT_FOOT: "RIGHT_FOOT",
}

const KP_NOSE := 0
const KP_LEFT_EYE := 1
const KP_RIGHT_EYE := 2
const KP_LEFT_EAR := 3
const KP_RIGHT_EAR := 4
const KP_LEFT_SHOULDER := 5
const KP_RIGHT_SHOULDER := 6
const KP_LEFT_ELBOW := 7
const KP_RIGHT_ELBOW := 8
const KP_LEFT_WRIST := 9
const KP_RIGHT_WRIST := 10
const KP_LEFT_HIP := 11
const KP_RIGHT_HIP := 12
const KP_LEFT_KNEE := 13
const KP_RIGHT_KNEE := 14
const KP_LEFT_ANKLE := 15
const KP_RIGHT_ANKLE := 16
const KEYPOINT_COUNT := 17

const KEYPOINT_NAMES := [
	"nose", "left_eye", "right_eye", "left_ear", "right_ear",
	"left_shoulder", "right_shoulder", "left_elbow", "right_elbow",
	"left_wrist", "right_wrist", "left_hip", "right_hip",
	"left_knee", "right_knee", "left_ankle", "right_ankle",
]

## Minimum visible keypoints that prove each body part is present.
const PART_REQUIREMENTS := {
	Part.HEAD: [KP_NOSE, KP_LEFT_EYE, KP_RIGHT_EYE, KP_LEFT_EAR, KP_RIGHT_EAR],
	Part.UPPER_BODY: [KP_LEFT_SHOULDER, KP_RIGHT_SHOULDER],
	Part.TORSO: [KP_LEFT_SHOULDER, KP_RIGHT_SHOULDER, KP_LEFT_HIP, KP_RIGHT_HIP],
	Part.LEFT_ARM: [KP_LEFT_SHOULDER, KP_LEFT_ELBOW],
	Part.RIGHT_ARM: [KP_RIGHT_SHOULDER, KP_RIGHT_ELBOW],
	Part.LEFT_HAND: [KP_LEFT_WRIST],
	Part.RIGHT_HAND: [KP_RIGHT_WRIST],
	Part.LEFT_LEG: [KP_LEFT_HIP, KP_LEFT_KNEE],
	Part.RIGHT_LEG: [KP_RIGHT_HIP, KP_RIGHT_KNEE],
	Part.LEFT_FOOT: [KP_LEFT_ANKLE],
	Part.RIGHT_FOOT: [KP_RIGHT_ANKLE],
}

const KILL_ZONES := [Part.HEAD, Part.TORSO]
const LIMB_ZONES := [Part.LEFT_ARM, Part.RIGHT_ARM, Part.LEFT_HAND, Part.RIGHT_HAND, Part.LEFT_LEG, Part.RIGHT_LEG, Part.LEFT_FOOT, Part.RIGHT_FOOT]


static func is_visible(keypoint: Variant, threshold: float = 0.35) -> bool:
	if typeof(keypoint) != TYPE_DICTIONARY:
		return false
	if not keypoint.has("v"):
		return true
	return float(keypoint["v"]) >= threshold


static func keypoint(keypoints: Array, index: int) -> Variant:
	if index < 0 or index >= keypoints.size():
		return null
	return keypoints[index]


static func keypoint_pos(keypoints: Array, index: int) -> Vector2:
	var kp: Variant = keypoint(keypoints, index)
	if typeof(kp) != TYPE_DICTIONARY:
		return Vector2.ZERO
	return Vector2(float(kp.get("x", 0.0)), float(kp.get("y", 0.0)))


static func visible_count(keypoints: Array, threshold: float = 0.35) -> int:
	var count := 0
	for i in range(mini(keypoints.size(), KEYPOINT_COUNT)):
		if is_visible(keypoints[i], threshold):
			count += 1
	return count


static func present_parts(keypoints: Array, threshold: float = 0.35) -> Array:
	## Returns deduplicated list of Part values that are proven visible.
	var parts: Array = []
	for part in PART_REQUIREMENTS.keys():
		var needed: Array = PART_REQUIREMENTS[part]
		var visible_needed := 0
		for idx in needed:
			if is_visible(keypoint(keypoints, idx), threshold):
				visible_needed += 1
		var enough := false
		if part == Part.HEAD:
			# Head: any 2 facial keypoints, or nose alone with good confidence.
			enough = visible_needed >= 2 or (is_visible(keypoint(keypoints, KP_NOSE), threshold) and float(keypoint(keypoints, KP_NOSE).get("v", 0.0)) >= 0.5)
		elif part == Part.TORSO:
			enough = visible_needed >= 3
		elif part == Part.LEFT_HAND or part == Part.RIGHT_HAND or part == Part.LEFT_FOOT or part == Part.RIGHT_FOOT:
			enough = visible_needed >= 1
		else:
			enough = visible_needed >= 2
		if enough:
			parts.append(part)
	return parts


static func has_part(parts: Array, part: int) -> bool:
	return parts.has(part)


static func is_full_body(keypoints: Array, threshold: float = 0.35) -> bool:
	## Full body: head or shoulders, both hips, at least one knee and one ankle.
	var head_or_shoulders := is_visible(keypoint(keypoints, KP_NOSE), threshold) or is_visible(keypoint(keypoints, KP_LEFT_SHOULDER), threshold) or is_visible(keypoint(keypoints, KP_RIGHT_SHOULDER), threshold)
	var hips := is_visible(keypoint(keypoints, KP_LEFT_HIP), threshold) or is_visible(keypoint(keypoints, KP_RIGHT_HIP), threshold)
	var knees := is_visible(keypoint(keypoints, KP_LEFT_KNEE), threshold) or is_visible(keypoint(keypoints, KP_RIGHT_KNEE), threshold)
	var ankles := is_visible(keypoint(keypoints, KP_LEFT_ANKLE), threshold) or is_visible(keypoint(keypoints, KP_RIGHT_ANKLE), threshold)
	return head_or_shoulders and hips and knees and ankles


static func is_partial_body(keypoints: Array, threshold: float = 0.35) -> bool:
	## Partial body: enough keypoints for a confident target, but not full body.
	var count := visible_count(keypoints, threshold)
	return count >= 2 and not is_full_body(keypoints, threshold)


static func classify(keypoints: Array, threshold: float = 0.35) -> Dictionary:
	var parts := present_parts(keypoints, threshold)
	var full := is_full_body(keypoints, threshold)
	var count := visible_count(keypoints, threshold)
	var confidence_factor := clampf(float(count) / 9.0, 0.4, 1.0)
	return {
		"parts": parts,
		"full_body": full,
		"partial_body": count >= 2 and not full,
		"visible_keypoints": count,
		"head_visible": parts.has(Part.HEAD) or parts.has(Part.UPPER_BODY),
		"confidence_factor": confidence_factor,
	}


static func part_anchor(keypoints: Array, part: int) -> Dictionary:
	## Returns {position: Vector2, valid: bool, radius: float} in normalized image space.
	match part:
		Part.HEAD:
			var head_kps: Array = []
			for idx in [KP_NOSE, KP_LEFT_EYE, KP_RIGHT_EYE, KP_LEFT_EAR, KP_RIGHT_EAR]:
				if is_visible(keypoint(keypoints, idx)):
					head_kps.append(keypoint_pos(keypoints, idx))
			if head_kps.is_empty():
				return {"position": Vector2.ZERO, "valid": false, "radius": 0.0}
			return {"position": _mean(head_kps), "valid": true, "radius": 0.045}
		Part.TORSO:
			var pts: Array = []
			for idx in [KP_LEFT_SHOULDER, KP_RIGHT_SHOULDER, KP_LEFT_HIP, KP_RIGHT_HIP]:
				if is_visible(keypoint(keypoints, idx)):
					pts.append(keypoint_pos(keypoints, idx))
			if pts.size() < 2:
				return {"position": Vector2.ZERO, "valid": false, "radius": 0.0}
			var radius := 0.08
			if pts.size() >= 3:
				radius = 0.11
			return {"position": _mean(pts), "valid": true, "radius": radius}
		Part.UPPER_BODY:
			var upper: Array = []
			for idx in [KP_NOSE, KP_LEFT_SHOULDER, KP_RIGHT_SHOULDER]:
				if is_visible(keypoint(keypoints, idx)):
					upper.append(keypoint_pos(keypoints, idx))
			if upper.is_empty():
				return {"position": Vector2.ZERO, "valid": false, "radius": 0.0}
			return {"position": _mean(upper), "valid": true, "radius": 0.09}
		_:
			var needed: Array = PART_REQUIREMENTS.get(part, [])
			var limb_pts: Array = []
			for idx in needed:
				if is_visible(keypoint(keypoints, idx)):
					limb_pts.append(keypoint_pos(keypoints, idx))
			if limb_pts.is_empty():
				return {"position": Vector2.ZERO, "valid": false, "radius": 0.0}
			return {"position": _mean(limb_pts), "valid": true, "radius": 0.055}


static func hit_zones(keypoints: Array, threshold: float = 0.35) -> Array:
	## Builds a list of hittable zones from visible parts. Partial bodies give
	## fewer zones, but they are still hittable.
	var zones: Array = []
	for part in present_parts(keypoints, threshold):
		var anchor := part_anchor(keypoints, part)
		if bool(anchor["valid"]):
			zones.append({
				"part": part,
				"name": PART_NAMES.get(part, "UNKNOWN"),
				"position": anchor["position"],
				"radius": anchor["radius"],
				"kill_zone": KILL_ZONES.has(part),
			})
	return zones


static func _mean(points: Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in points:
		sum += p
	return sum / float(points.size())
