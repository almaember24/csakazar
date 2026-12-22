extends Node
## Global session state. Autoload: GameState.

signal state_changed(key: String)

const SAFETY_TEXT := """ATLAS AR SAFETY BRIEFING

1. Only play in a safe, open area. Stay away from roads, stairs, water, cliffs and glass.
2. Never run while looking at your screen. Walk. Watch your real surroundings.
3. Only registered players who gave consent can be targeted. Never aim at strangers.
4. Camera frames are analysed on this device. No raw video is uploaded or stored.
5. Stop playing at once if you feel dizzy, tired or too hot.
6. Ask the people around you before you start a match.
7. This is a game. It uses virtual lasers only. No real emitters are involved.

By continuing you confirm that you accept this briefing and that you play at your own risk."""

var player_id: String = ""
var player_name: String = "RECRUIT"
var auth_token: String = ""
var team: int = AtlasConstants.Team.RED
var selected_mode: int = AtlasConstants.GameMode.PRACTICE
var selected_weapon: String = "rifle"
var safety_accepted: bool = false
var camera_consent: bool = false
var current_room_id: String = ""
var current_match_id: String = ""
var server_url: String = ""

# Runtime: last match result (for results screen and profile update).
var last_match_summary: Dictionary = {}

# Current screen name, used by tests and analytics-free debugging.
var current_screen: String = "boot"


func set_value(key: String, value: Variant) -> void:
	set(key, value)
	state_changed.emit(key)


func accept_safety() -> void:
	safety_accepted = true
	state_changed.emit("safety_accepted")


func set_camera_consent(value: bool) -> void:
	camera_consent = value
	state_changed.emit("camera_consent")


func is_targetable() -> bool:
	## A player is a valid target only with active participation + camera consent.
	return safety_accepted and camera_consent and player_id != ""


func reset_match() -> void:
	current_room_id = ""
	current_match_id = ""
	last_match_summary = {}
