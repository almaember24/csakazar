class_name MatchRules
extends RefCounted
## Local match state for practice mode. Online matches use the server as the
## source of truth; the same rules exist in backend/src/combat/match.ts.

const SCORE_LIMITS := {
	AtlasConstants.GameMode.TEAM_DEATHMATCH: 30,
	AtlasConstants.GameMode.FREE_FOR_ALL: 20,
	AtlasConstants.GameMode.CAPTURE_ZONE: 60,
	AtlasConstants.GameMode.ELIMINATION: 0,
	AtlasConstants.GameMode.PRACTICE: 0,
}

const TIME_LIMITS := {
	AtlasConstants.GameMode.TEAM_DEATHMATCH: 300.0,
	AtlasConstants.GameMode.FREE_FOR_ALL: 300.0,
	AtlasConstants.GameMode.CAPTURE_ZONE: 300.0,
	AtlasConstants.GameMode.ELIMINATION: 180.0,
	AtlasConstants.GameMode.PRACTICE: 0.0,
}

const RESPAWN_TIME := 3.0
const ASSIST_WINDOW := 5.0

var mode: int = AtlasConstants.GameMode.PRACTICE
var time_left: float = 0.0
var elapsed: float = 0.0
var team_scores: Dictionary = {0: 0, 1: 0}
var running: bool = false
var finished: bool = false
var winner_team: int = AtlasConstants.Team.NONE
var zone_owner: int = AtlasConstants.Team.NONE
var zone_progress: Dictionary = {0: 0.0, 1: 0.0}

var players: Dictionary = {}  # id -> {id, name, team, kills, deaths, assists, score, streak, alive, respawn_at, last_damagers: {attacker: time}}
var events: Array = []        # kill feed / notifications


func _init(game_mode: int = AtlasConstants.GameMode.PRACTICE) -> void:
	mode = game_mode
	time_left = float(TIME_LIMITS.get(mode, 0.0))


func start() -> void:
	running = true
	finished = false
	elapsed = 0.0
	time_left = float(TIME_LIMITS.get(mode, 0.0))
	team_scores = {0: 0, 1: 0}
	events.clear()


func add_player(player_id: String, player_name: String, team: int) -> void:
	players[player_id] = {
		"id": player_id,
		"name": player_name,
		"team": team,
		"kills": 0,
		"deaths": 0,
		"assists": 0,
		"score": 0,
		"streak": 0,
		"best_streak": 0,
		"alive": true,
		"respawn_at": 0.0,
		"last_damagers": {},
	}


func tick(dt: float, zone_contested_by: int = AtlasConstants.Team.NONE) -> Array:
	## Advances timers. Returns a list of events produced this tick.
	var out: Array = []
	if not running or finished:
		return out
	elapsed += dt
	if float(TIME_LIMITS.get(mode, 0.0)) > 0.0:
		time_left = maxf(0.0, time_left - dt)
	# Respawns
	for id in players.keys():
		var p: Dictionary = players[id]
		if not bool(p["alive"]) and float(p["respawn_at"]) > 0.0 and elapsed >= float(p["respawn_at"]):
			p["alive"] = true
			p["respawn_at"] = 0.0
			out.append({"type": "respawn", "player": id})
		# Purge old damagers outside assist window
		var damagers: Dictionary = p["last_damagers"]
		for attacker in damagers.keys():
			if elapsed - float(damagers[attacker]) > ASSIST_WINDOW:
				damagers.erase(attacker)
	# Capture the zone scoring
	if mode == AtlasConstants.GameMode.CAPTURE_ZONE and zone_contested_by != AtlasConstants.Team.NONE:
		zone_progress[zone_contested_by] = float(zone_progress[zone_contested_by]) + dt
		zone_owner = zone_contested_by
		if float(zone_progress[zone_contested_by]) >= 1.0:
			zone_progress[zone_contested_by] = 0.0
			team_scores[zone_contested_by] = int(team_scores[zone_contested_by]) + 1
			out.append({"type": "zone_capture", "team": zone_contested_by})
	if not finished:
		var win := check_win()
		if win != -1:
			finished = true
			running = false
			winner_team = win
			out.append({"type": "match_end", "winner": win})
	return out


func register_damage(attacker_id: String, target_id: String) -> void:
	if not players.has(target_id) or not players.has(attacker_id):
		return
	var target: Dictionary = players[target_id]
	target["last_damagers"][attacker_id] = elapsed


func register_kill(attacker_id: String, victim_id: String) -> Dictionary:
	## Applies kill, death, assists, streaks and team score. Returns summary.
	var result := {"killer": attacker_id, "victim": victim_id, "assists": [], "streak": 0, "team_score": false}
	if players.has(victim_id):
		var victim: Dictionary = players[victim_id]
		victim["deaths"] = int(victim["deaths"]) + 1
		victim["alive"] = false
		victim["streak"] = 0
		victim["respawn_at"] = elapsed + RESPAWN_TIME
		# Assists: everyone else who damaged the victim in the window.
		for helper in victim["last_damagers"].keys():
			if helper != attacker_id and players.has(helper):
				players[helper]["assists"] = int(players[helper]["assists"]) + 1
				players[helper]["score"] = int(players[helper]["score"]) + 25
				result["assists"].append(helper)
		victim["last_damagers"].clear()
	if players.has(attacker_id):
		var killer: Dictionary = players[attacker_id]
		killer["kills"] = int(killer["kills"]) + 1
		killer["streak"] = int(killer["streak"]) + 1
		killer["best_streak"] = maxi(int(killer["best_streak"]), int(killer["streak"]))
		killer["score"] = int(killer["score"]) + 100
		result["streak"] = int(killer["streak"])
		if mode == AtlasConstants.GameMode.TEAM_DEATHMATCH or mode == AtlasConstants.GameMode.CAPTURE_ZONE:
			var team: int = int(killer["team"])
			if team != AtlasConstants.Team.NONE:
				team_scores[team] = int(team_scores[team]) + 1
				result["team_score"] = true
		elif mode == AtlasConstants.GameMode.FREE_FOR_ALL or mode == AtlasConstants.GameMode.ELIMINATION:
			pass  # score is per player
		if mode == AtlasConstants.GameMode.ELIMINATION:
			# Elimination: a dead player stays out. If one team has no one alive, the other wins.
			var alive_red := count_alive(AtlasConstants.Team.RED)
			var alive_blue := count_alive(AtlasConstants.Team.BLUE)
			if alive_red == 0 or alive_blue == 0:
				finished = true
				running = false
				winner_team = AtlasConstants.Team.BLUE if alive_red == 0 else AtlasConstants.Team.RED
	events.append({"type": "kill", "attacker": attacker_id, "victim": victim_id, "assists": result["assists"], "streak": result["streak"], "time": elapsed})
	return result


func count_alive(team: int) -> int:
	var count := 0
	for id in players.keys():
		var p: Dictionary = players[id]
		if int(p["team"]) == team and bool(p["alive"]):
			count += 1
	return count


func check_win() -> int:
	## Returns winning team, or -1 if the match continues.
	if finished and winner_team != -1:
		return winner_team if winner_team >= 0 else AtlasConstants.Team.NONE
	match mode:
		AtlasConstants.GameMode.TEAM_DEATHMATCH, AtlasConstants.GameMode.CAPTURE_ZONE:
			var limit: int = int(SCORE_LIMITS[mode])
			if int(team_scores[0]) >= limit:
				return AtlasConstants.Team.RED
			if int(team_scores[1]) >= limit:
				return AtlasConstants.Team.BLUE
			if float(TIME_LIMITS[mode]) > 0.0 and time_left <= 0.0:
				if int(team_scores[0]) == int(team_scores[1]):
					return AtlasConstants.Team.NONE
				return AtlasConstants.Team.RED if int(team_scores[0]) > int(team_scores[1]) else AtlasConstants.Team.BLUE
		AtlasConstants.GameMode.FREE_FOR_ALL:
			var limit: int = int(SCORE_LIMITS[mode])
			for id in players.keys():
				if int(players[id]["kills"]) >= limit:
					return int(players[id]["team"])
			if time_left <= 0.0:
				return top_killer_team()
		AtlasConstants.GameMode.ELIMINATION:
			if float(TIME_LIMITS[mode]) > 0.0 and time_left <= 0.0:
				var r := count_alive(AtlasConstants.Team.RED)
				var b := count_alive(AtlasConstants.Team.BLUE)
				if r == b:
					return AtlasConstants.Team.NONE
				return AtlasConstants.Team.RED if r > b else AtlasConstants.Team.BLUE
		AtlasConstants.GameMode.PRACTICE:
			return -1
	return -1


func top_killer_team() -> int:
	var best_id := ""
	var best_kills := -1
	for id in players.keys():
		if int(players[id]["kills"]) > best_kills:
			best_kills = int(players[id]["kills"])
			best_id = id
	if best_id == "":
		return AtlasConstants.Team.NONE
	return int(players[best_id]["team"])


func player_score(player_id: String) -> int:
	if players.has(player_id):
		var p: Dictionary = players[player_id]
		if mode == AtlasConstants.GameMode.FREE_FOR_ALL:
			return int(p["kills"])
		return int(p["score"])
	return 0


func summary() -> Dictionary:
	return {
		"mode": AtlasConstants.mode_to_string(mode),
		"winner": winner_team,
		"team_scores": {"red": int(team_scores[0]), "blue": int(team_scores[1])},
		"players": players,
		"duration": elapsed,
	}
