extends Node
## Player profile, loadout and local stats cache. Autoload: ProfileStore.
## Guest account by default. No personal data is collected.

signal profile_changed

const PROFILE_PATH := "user://profile.json"

var profile: Dictionary = {}


func _ready() -> void:
	load_profile()


func default_profile() -> Dictionary:
	return {
		"player_id": "",
		"name": "RECRUIT",
		"is_guest": true,
		"level": 1,
		"xp": 0,
		"wins": 0,
		"losses": 0,
		"kills": 0,
		"deaths": 0,
		"assists": 0,
		"matches": 0,
		"loadout": {
			"primary": "rifle",
			"unlocked": ["rifle", "rapid", "cannon", "precision", "experimental"],
		},
		"created_at": 0,
	}


func load_profile() -> void:
	profile = default_profile()
	if FileAccess.file_exists(PROFILE_PATH):
		var f := FileAccess.open(PROFILE_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				merge_into(profile, parsed)
	if str(profile["player_id"]) == "":
		profile["player_id"] = generate_guest_id()
		profile["created_at"] = int(Time.get_unix_time_from_system())
		save_profile()
	GameState.player_id = str(profile["player_id"])
	GameState.player_name = str(profile["name"])
	GameState.selected_weapon = str(profile["loadout"].get("primary", "rifle"))


func merge_into(base: Dictionary, extra: Dictionary) -> void:
	for key in extra.keys():
		if base.has(key) and typeof(base[key]) == TYPE_DICTIONARY and typeof(extra[key]) == TYPE_DICTIONARY:
			merge_into(base[key], extra[key])
		else:
			base[key] = extra[key]


func generate_guest_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(12)
	return "g_" + bytes.hex_encode()


func save_profile() -> void:
	var f := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(profile, "\t"))
	profile_changed.emit()


func set_player_name(new_name: String) -> void:
	var clean := sanitize_name(new_name)
	profile["name"] = clean
	GameState.player_name = clean
	save_profile()


static func sanitize_name(raw: String) -> String:
	var out := ""
	for ch in raw.strip_edges():
		if ch.to_upper() >= "A" and ch.to_upper() <= "Z" or ch >= "0" and ch <= "9" or ch == "_" or ch == "-":
			out += ch.to_upper()
		if out.length() >= 14:
			break
	if out.length() < 2:
		out = "RECRUIT"
	return out


func apply_server_profile(server_profile: Dictionary) -> void:
	for key in ["name", "level", "xp", "wins", "losses", "kills", "deaths", "assists", "matches"]:
		if server_profile.has(key):
			profile[key] = server_profile[key]
	if server_profile.has("player_id"):
		profile["player_id"] = server_profile["player_id"]
		GameState.player_id = str(profile["player_id"])
	if server_profile.has("loadout") and typeof(server_profile["loadout"]) == TYPE_DICTIONARY:
		merge_into(profile["loadout"], server_profile["loadout"])
	GameState.player_name = str(profile["name"])
	save_profile()


func set_loadout(weapon_id: String) -> void:
	profile["loadout"]["primary"] = weapon_id
	GameState.selected_weapon = weapon_id
	save_profile()


func add_local_stats(kills: int, deaths: int, assists: int, win: bool) -> void:
	profile["matches"] = int(profile.get("matches", 0)) + 1
	profile["kills"] = int(profile.get("kills", 0)) + kills
	profile["deaths"] = int(profile.get("deaths", 0)) + deaths
	profile["assists"] = int(profile.get("assists", 0)) + assists
	if win:
		profile["wins"] = int(profile.get("wins", 0)) + 1
	else:
		profile["losses"] = int(profile.get("losses", 0)) + 1
	var gained_xp := kills * 25 + assists * 10 + (50 if win else 10)
	profile["xp"] = int(profile.get("xp", 0)) + gained_xp
	profile["level"] = 1 + int(profile["xp"]) / 500
	save_profile()


func kd_ratio() -> float:
	var deaths: int = int(profile.get("deaths", 0))
	if deaths <= 0:
		return float(profile.get("kills", 0))
	return float(profile.get("kills", 0)) / float(deaths)
