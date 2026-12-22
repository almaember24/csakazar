class_name AtlasProtocol
extends RefCounted
## ATLAS AR network protocol, version 1. JSON over secure WebSocket (WSS).
## Message envelope: {"t": "<type>", "d": { ...payload }, "v": 1}
## Full specification: documentation/NETWORK_PROTOCOL.md

const VERSION := 1

# Client -> Server
const C_AUTH_GUEST := "auth_guest"
const C_RENAME := "rename"
const C_GET_PROFILE := "get_profile"
const C_GET_LEADERBOARD := "get_leaderboard"
const C_CREATE_ROOM := "create_room"
const C_JOIN_ROOM := "join_room"
const C_LEAVE_ROOM := "leave_room"
const C_QUICK_MATCH := "quick_match"
const C_CANCEL_QUEUE := "cancel_queue"
const C_SET_CONSENT := "set_consent"
const C_SET_READY := "set_ready"
const C_SET_WEAPON := "set_weapon"
const C_START_MATCH := "start_match"
const C_POSITION := "position"
const C_FIRE := "fire"
const C_RELOAD := "reload"
const C_PING := "ping"

# Server -> Client
const S_AUTH_OK := "auth_ok"
const S_PROFILE := "profile"
const S_LEADERBOARD := "leaderboard"
const S_ROOM_STATE := "room_state"
const S_ROOM_LEFT := "room_left"
const S_QUEUE_STATE := "queue_state"
const S_MATCH_START := "match_start"
const S_MATCH_STATE := "match_state"
const S_MATCH_EVENT := "match_event"
const S_SHOT_RESULT := "shot_result"
const S_DAMAGE := "damage"
const S_MATCH_END := "match_end"
const S_PONG := "pong"
const S_ERROR := "error"
const S_WELCOME := "welcome"


static func encode(type: String, payload: Dictionary = {}) -> String:
	return JSON.stringify({"t": type, "d": payload, "v": VERSION})


static func decode(text: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"t": "", "d": {}, "valid": false}
	if not parsed.has("t") or typeof(parsed["t"]) != TYPE_STRING:
		return {"t": "", "d": {}, "valid": false}
	var payload: Dictionary = {}
	if parsed.has("d") and typeof(parsed["d"]) == TYPE_DICTIONARY:
		payload = parsed["d"]
	return {"t": str(parsed["t"]), "d": payload, "v": int(parsed.get("v", 0)), "valid": true}


static func vec3_to_array(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


static func array_to_vec3(a: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if typeof(a) == TYPE_ARRAY and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback
