extends Node
## ATLAS AR headless test suite.
## Run: godot --headless --path . res://tests/test_runner.tscn
## Exit code 0 = all tests passed, 1 = failures.

var passed: int = 0
var failed: int = 0
var failures: Array = []
var current_suite: String = ""


func _ready() -> void:
	print("=== ATLAS AR TEST SUITE ===")
	_run_all()
	print("=== RESULT: %d passed, %d failed ===" % [passed, failed])
	for f in failures:
		print("FAILED: " + str(f))
	await get_tree().process_frame
	get_tree().quit(1 if failed > 0 else 0)


func suite(name_text: String) -> void:
	current_suite = name_text
	print("-- " + name_text)


func check(condition: bool, test_name: String, detail: String = "") -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		var msg := "%s :: %s %s" % [current_suite, test_name, detail]
		failures.append(msg)
		print("   FAIL " + test_name + " " + detail)


func approx(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps


func _run_all() -> void:
	test_constants()
	test_profile()
	test_settings()
	test_weapons()
	test_health()
	test_match_rules()
	test_hit_validator()
	test_weapon_controller()
	test_body_parts()
	test_tracker()
	test_target_policy()
	test_platform_ar()
	test_vision_fallback()
	test_protocol()
	test_perf()


# ---------------------------------------------------------------------------

func test_constants() -> void:
	suite("constants")
	check(AtlasConstants.mode_from_string("tdm") == AtlasConstants.GameMode.TEAM_DEATHMATCH, "mode tdm")
	check(AtlasConstants.mode_from_string("ffa") == AtlasConstants.GameMode.FREE_FOR_ALL, "mode ffa")
	check(AtlasConstants.mode_from_string("ctz") == AtlasConstants.GameMode.CAPTURE_ZONE, "mode ctz")
	check(AtlasConstants.mode_from_string("elimination") == AtlasConstants.GameMode.ELIMINATION, "mode elimination")
	check(AtlasConstants.mode_from_string("practice") == AtlasConstants.GameMode.PRACTICE, "mode practice")
	check(AtlasConstants.mode_from_string("nonsense") == AtlasConstants.GameMode.TEAM_DEATHMATCH, "mode fallback")
	check(AtlasConstants.team_from_string("RED") == AtlasConstants.Team.RED, "team red")
	check(AtlasConstants.team_from_string("blue") == AtlasConstants.Team.BLUE, "team blue")
	check(AtlasConstants.team_to_string(AtlasConstants.Team.NONE) == "NONE", "team none")
	check(AtlasConstants.mode_to_string(AtlasConstants.GameMode.CAPTURE_ZONE) == "ctz", "mode to string")
	check(AtlasConstants.GAME_VERSION == "1.0.0", "version")


func test_profile() -> void:
	suite("profile")
	check(ProfileStore.sanitize_name("  a!b@c#d  ") == "ABCD", "sanitize strips symbols")
	check(ProfileStore.sanitize_name("x") == "RECRUIT", "short name fallback")
	check(ProfileStore.sanitize_name("abcdefghijklmnopqrstuvwxyz") == "ABCDEFGHIJKLMN", "name max 14 chars")
	check(ProfileStore.profile.has("player_id") and str(ProfileStore.profile["player_id"]) != "", "guest id exists")
	check(str(ProfileStore.profile["player_id"]).begins_with("g_"), "guest id prefix")
	check(ProfileStore.profile["is_guest"] == true, "guest flag")
	var p := ProfileStore.default_profile()
	check(p["loadout"]["unlocked"].size() == 5, "all 5 weapons unlocked")
	var kd_before := ProfileStore.kd_ratio()
	check(kd_before >= 0.0, "kd ratio valid")


func test_settings() -> void:
	suite("settings")
	check(SettingsStore.get_value("quality") in [0, 1, 2, 3], "quality default valid")
	check(SettingsStore.quality_scale() > 0.0, "quality scale")
	SettingsStore.set_value("quality", 0)
	check(approx(SettingsStore.quality_scale(), 0.6), "low quality scale 0.6")
	SettingsStore.set_value("quality", 2)
	check(SettingsStore.quality_name() == "HIGH", "quality name")
	check(SettingsStore.get_value("inference_fps") >= 5, "inference fps default")
	# reload persisted value
	SettingsStore.set_value("look_sensitivity", 1.25)
	SettingsStore.load_settings()
	check(approx(float(SettingsStore.get_value("look_sensitivity")), 1.25), "settings persist to disk")
	SettingsStore.set_value("look_sensitivity", 1.0)


func test_weapons() -> void:
	suite("weapons")
	check(WeaponDB.all_ids().size() == 5, "5 weapons")
	var names := {}
	var sounds := {}
	for id in WeaponDB.all_ids():
		var w := WeaponDB.get_weapon(id)
		names[w["name"]] = true
		sounds[w["fire_sound"]] = true
		check(float(w["damage"]) > 0.0, "damage positive " + id)
		check(float(w["cooldown"]) > 0.0, "cooldown positive " + id)
		check(approx(float(w["cooldown"]), 1.0 / float(w["fire_rate"]), 0.02), "cooldown = 1/fire_rate " + id)
		check(int(w["magazine"]) > 0, "magazine " + id)
		check(float(w["reload_time"]) > 0.0, "reload time " + id)
		check(float(w["projectile_speed"]) > 0.0, "projectile speed " + id)
		check(Sound.has_sound(str(w["fire_sound"])), "fire sound exists " + id)
		check(Sound.has_sound(str(w["reload_sound"])), "reload sound exists " + id)
		check(str(w["hud_style"]) != "", "hud style " + id)
	check(names.size() == 5, "unique weapon names")
	check(sounds.size() == 5, "unique firing sounds")
	check(WeaponDB.get_weapon("missing").get("id", "") == "rifle", "unknown weapon fallback")
	check(float(WeaponDB.get_weapon("cannon")["damage"]) > float(WeaponDB.get_weapon("rapid")["damage"]), "cannon hits harder than rapid")
	check(float(WeaponDB.get_weapon("precision")["damage"]) > float(WeaponDB.get_weapon("rifle")["damage"]), "precision hits harder than rifle")
	check(WeaponDB.damage_per_second("rapid") > WeaponDB.damage_per_second("precision"), "rapid has higher dps than precision")


func test_health() -> void:
	suite("health")
	var hp := HealthSystem.new()
	hp.reset()
	hp.spawn_protection = 0.0
	# Shield absorbs first
	var r := hp.apply_damage(20.0, 20.0, "a")
	check(not bool(r["killed"]), "shield absorb no kill")
	check(approx(hp.shield, 30.0), "shield reduced")
	check(approx(float(r["shield_absorbed"]), 20.0), "shield absorbed amount")
	check(approx(hp.health, 90.0), "overflow halves health damage")
	# Shields strip then health
	hp.shield = 0.0
	hp.health = 100.0
	r = hp.apply_damage(30.0, 30.0, "b")
	check(approx(hp.health, 70.0), "health damage when shield down")
	check(not bool(r["killed"]), "still alive")
	# Lethal
	r = hp.apply_damage(200.0, 100.0, "b")
	check(bool(r["killed"]), "lethal damage kills")
	check(not hp.alive, "alive flag false")
	check(bool(hp.apply_damage(10.0, 0.0)["blocked"]), "dead player cannot take damage")
	check(approx(hp.health, 0.0), "dead player health stays 0")
	# Spawn protection
	hp.respawn()
	check(approx(hp.health, 100.0) and approx(hp.shield, 50.0), "respawn restores")
	check(bool(hp.apply_damage(50.0, 50.0, "x")["blocked"]), "spawn protection blocks")
	check(approx(hp.health, 100.0), "spawn protection no damage")
	hp.tick(2.5)
	r = hp.apply_damage(10.0, 10.0, "x")
	check(not bool(r["blocked"]), "damage after spawn protection")
	# Shield regen
	hp.shield = 0.0
	hp.shield_regen_delay = 0.0
	hp.tick(5.0)
	check(hp.shield > 0.0, "shield regenerates")
	# Multiplier (limb hit 0.7)
	var hp2 := HealthSystem.new()
	hp2.spawn_protection = 0.0
	hp2.shield = 0.0
	hp2.apply_damage(100.0, 0.0, "x", 0.7)
	check(approx(hp2.health, 30.0), "limb multiplier 0.7")


func test_match_rules() -> void:
	suite("match rules")
	# TDM
	var m := MatchRules.new(AtlasConstants.GameMode.TEAM_DEATHMATCH)
	m.start()
	m.add_player("p1", "ALPHA", AtlasConstants.Team.RED)
	m.add_player("p2", "BRAVO", AtlasConstants.Team.BLUE)
	m.add_player("p3", "CHARLIE", AtlasConstants.Team.BLUE)
	check(approx(m.time_left, 300.0), "tdm timer 300s")
	m.register_damage("p2", "p1")
	m.register_damage("p3", "p1")
	var res := m.register_kill("p2", "p1")
	check(int(m.players["p2"]["kills"]) == 1, "killer kill counted")
	check(int(m.players["p1"]["deaths"]) == 1, "victim death counted")
	check(int(m.players["p3"]["assists"]) == 1, "assist counted")
	check(res["assists"].has("p3"), "assist returned")
	check(int(m.team_scores[AtlasConstants.Team.BLUE]) == 1, "blue team score")
	check(int(m.players["p2"]["streak"]) == 1, "kill streak")
	check(not bool(m.players["p1"]["alive"]), "victim dead")
	# Respawn after RESPAWN_TIME
	var events := m.tick(MatchRules.RESPAWN_TIME + 0.1)
	var respawned := false
	for e in events:
		if e["type"] == "respawn" and e["player"] == "p1":
			respawned = true
	check(respawned, "respawn event emitted")
	check(bool(m.players["p1"]["alive"]), "victim respawned")
	# Assists expire after window
	m.register_damage("p3", "p2")
	var r2 := m.register_kill("p1", "p2")
	check(r2["assists"].has("p3"), "assist inside window")
	m.register_damage("p2", "p1")  # registers on p1? no: attacker p2 on target p1
	m.register_kill("p2", "p1")   # immediate kill, no old damagers
	# Win condition
	m.team_scores[AtlasConstants.Team.RED] = 29
	m.register_kill("p1", "p2")
	var win := m.check_win()
	check(win == AtlasConstants.Team.RED, "red wins at 30")
	var tick_events := m.tick(0.1)
	var ended := false
	for e in tick_events:
		if e["type"] == "match_end":
			ended = true
	check(ended and m.finished, "match end event on limit")
	# Timer expiry
	var m2 := MatchRules.new(AtlasConstants.GameMode.TEAM_DEATHMATCH)
	m2.start()
	m2.add_player("a", "A", AtlasConstants.Team.RED)
	m2.add_player("b", "B", AtlasConstants.Team.BLUE)
	m2.team_scores[AtlasConstants.Team.BLUE] = 3
	m2.team_scores[AtlasConstants.Team.RED] = 1
	m2.tick(301.0)
	check(m2.finished and m2.winner_team == AtlasConstants.Team.BLUE, "timer expiry awards leader")
	# FFA
	var ffa := MatchRules.new(AtlasConstants.GameMode.FREE_FOR_ALL)
	ffa.start()
	ffa.add_player("a", "A", AtlasConstants.Team.RED)
	ffa.add_player("b", "B", AtlasConstants.Team.BLUE)
	ffa.players["a"]["kills"] = 19
	ffa.register_kill("a", "b")
	check(ffa.check_win() == AtlasConstants.Team.RED, "ffa first to 20 wins")
	# Elimination: no respawn, last team standing
	var elim := MatchRules.new(AtlasConstants.GameMode.ELIMINATION)
	elim.start()
	elim.add_player("r1", "R1", AtlasConstants.Team.RED)
	elim.add_player("b1", "B1", AtlasConstants.Team.BLUE)
	elim.register_kill("r1", "b1")
	elim.tick(4.0)
	check(not bool(elim.players["b1"]["alive"]), "elimination no respawn")
	check(elim.finished and elim.winner_team == AtlasConstants.Team.RED, "elimination last team wins")
	# Capture the zone
	var ctz := MatchRules.new(AtlasConstants.GameMode.CAPTURE_ZONE)
	ctz.start()
	ctz.add_player("r1", "R1", AtlasConstants.Team.RED)
	var captured := false
	for i in range(12):
		for e in ctz.tick(0.1, AtlasConstants.Team.RED):
			if e["type"] == "zone_capture":
				captured = true
	check(captured, "zone capture event")
	check(int(ctz.team_scores[AtlasConstants.Team.RED]) >= 1, "zone capture scores")
	check(ctz.zone_owner == AtlasConstants.Team.RED, "zone owner set")
	# Summary
	var s := elim.summary()
	check(s.has("winner") and s.has("players") and s.has("team_scores"), "summary shape")


func test_hit_validator() -> void:
	suite("hit validator")
	var w := WeaponDB.get_weapon("rifle")
	check(not bool(HitValidator.can_fire(w, 10, 0.0, false, false, 0.0)["ok"]), "dead cannot fire")
	check(not bool(HitValidator.can_fire(w, 10, 0.0, true, true, 0.0)["ok"]), "reloading cannot fire")
	check(not bool(HitValidator.can_fire(w, 0, 0.0, false, true, 0.0)["ok"]), "empty cannot fire")
	check(not bool(HitValidator.can_fire(w, 10, 0.1, false, true, 0.0)["ok"]), "cooldown blocks")
	check(bool(HitValidator.can_fire(w, 10, 0.0, false, true, 0.0)["ok"]), "can fire when ready")
	check(not bool(HitValidator.validate_shot({"weapon_id": "nope"}, 0.0)["valid"]), "unknown weapon invalid")
	check(not bool(HitValidator.validate_shot({"weapon_id": "rifle", "weapon_used": "cannon"}, 0.0)["valid"]), "weapon mismatch invalid")
	check(not bool(HitValidator.validate_shot({"weapon_id": "rapid", "origin": Vector3.ZERO, "target_pos": Vector3(0, 0, -80)}, 0.0)["valid"]), "out of range invalid")
	check(bool(HitValidator.validate_shot({"weapon_id": "rapid", "origin": Vector3.ZERO, "target_pos": Vector3(0, 0, -10)}, 0.0)["valid"]), "in range valid")
	var dmg := HitValidator.compute_damage("cannon", 0.7)
	check(approx(float(dmg["damage"]), 55.0 * 0.7), "damage with multiplier")


func test_weapon_controller() -> void:
	suite("weapon controller")
	var wc := WeaponController.new("rifle")
	check(wc.ammo == 30 and wc.magazine == 30, "initial ammo")
	check(wc.try_fire(), "first shot fires")
	check(wc.ammo == 29, "ammo decrements")
	check(not wc.try_fire(), "cooldown blocks second shot")
	wc.tick(float(wc.weapon["cooldown"]) + 0.01)
	check(wc.try_fire(), "fires after cooldown")
	check(wc.start_reload(), "reload starts")
	check(not wc.try_fire(), "cannot fire while reloading")
	wc.tick(float(wc.weapon["reload_time"]) + 0.01)
	check(wc.ammo == 30 and not wc.reloading, "reload refills magazine")
	check(not wc.start_reload(), "no reload when full")
	wc.ammo = 0
	wc.tick(0.5)
	check(not wc.reloading, "auto reload waits a moment")
	wc.tick(WeaponController.AUTO_RELOAD_DELAY + 0.1)
	check(wc.reloading, "auto reload starts after delay")
	var dir := WeaponController.spread_direction(Vector3(0, 0, -1), 2.0)
	check(approx(dir.length(), 1.0), "spread direction normalized")
	var angle := rad_to_deg(Vector3(0, 0, -1).angle_to(dir))
	check(angle <= 2.05, "spread within cone")
	var exact := WeaponController.spread_direction(Vector3(0, 0, -1), 0.0)
	check(exact.is_equal_approx(Vector3(0, 0, -1)), "zero spread exact")
	var wc2 := WeaponController.new("unknown")
	check(wc2.weapon_id == "rifle", "unknown weapon controller fallback")


func _kp(x: float, y: float, v: float = 0.9) -> Dictionary:
	return {"x": x, "y": y, "z": 0.0, "v": v}


func _full_pose(offset: Vector2 = Vector2.ZERO) -> Array:
	var pts := [
		Vector2(0.50, 0.18), Vector2(0.48, 0.16), Vector2(0.52, 0.16), Vector2(0.46, 0.17), Vector2(0.54, 0.17),
		Vector2(0.42, 0.28), Vector2(0.58, 0.28), Vector2(0.38, 0.40), Vector2(0.62, 0.40),
		Vector2(0.36, 0.52), Vector2(0.64, 0.52), Vector2(0.45, 0.52), Vector2(0.55, 0.52),
		Vector2(0.45, 0.72), Vector2(0.55, 0.72), Vector2(0.45, 0.92), Vector2(0.55, 0.92),
	]
	var out: Array = []
	for p in pts:
		out.append(_kp(p.x + offset.x, p.y + offset.y))
	return out


func test_body_parts() -> void:
	suite("body parts")
	var kps := _full_pose()
	check(BodyPartModel.visible_count(kps) == 17, "17 visible keypoints")
	check(BodyPartModel.is_full_body(kps), "full body detected")
	check(not BodyPartModel.is_partial_body(kps), "full body is not partial")
	var parts := BodyPartModel.present_parts(kps)
	for part in [BodyPartModel.Part.HEAD, BodyPartModel.Part.UPPER_BODY, BodyPartModel.Part.TORSO, BodyPartModel.Part.LEFT_ARM, BodyPartModel.Part.RIGHT_ARM, BodyPartModel.Part.LEFT_HAND, BodyPartModel.Part.RIGHT_HAND, BodyPartModel.Part.LEFT_LEG, BodyPartModel.Part.RIGHT_LEG, BodyPartModel.Part.LEFT_FOOT, BodyPartModel.Part.RIGHT_FOOT]:
		check(parts.has(part), "full body part " + BodyPartModel.PART_NAMES[part])
	# Partial: only head + shoulders visible (person behind a wall)
	var partial: Array = []
	for i in range(17):
		partial.append(_kp(0, 0, 0.0))
	partial[0] = _kp(0.5, 0.3, 0.9)   # nose
	partial[1] = _kp(0.48, 0.28, 0.8) # left eye
	partial[2] = _kp(0.52, 0.28, 0.8) # right eye
	partial[5] = _kp(0.42, 0.4, 0.9)  # left shoulder
	partial[6] = _kp(0.58, 0.4, 0.9)  # right shoulder
	check(not BodyPartModel.is_full_body(partial), "partial is not full body")
	check(BodyPartModel.is_partial_body(partial), "partial body detected")
	var pparts := BodyPartModel.present_parts(partial)
	check(pparts.has(BodyPartModel.Part.HEAD), "partial head detected")
	check(pparts.has(BodyPartModel.Part.UPPER_BODY), "partial upper body detected")
	check(not pparts.has(BodyPartModel.Part.TORSO), "torso needs hips too")
	check(bool(BodyPartModel.classify(partial)["head_visible"]), "partial head visible flag")
	check(not pparts.has(BodyPartModel.Part.LEFT_LEG), "no legs in partial")
	var zones := BodyPartModel.hit_zones(partial)
	check(zones.size() >= 2, "partial body gives hit zones")
	var head_zone: Dictionary = {}
	for z in zones:
		if int(z["part"]) == BodyPartModel.Part.HEAD:
			head_zone = z
	check(not head_zone.is_empty() and bool(head_zone["kill_zone"]), "head zone is kill zone")
	# Legs only (person behind a car)
	var legs: Array = []
	for i in range(17):
		legs.append(_kp(0, 0, 0.0))
	legs[11] = _kp(0.45, 0.55, 0.9)
	legs[12] = _kp(0.55, 0.55, 0.9)
	legs[13] = _kp(0.45, 0.75, 0.9)
	legs[14] = _kp(0.55, 0.75, 0.9)
	legs[15] = _kp(0.45, 0.95, 0.9)
	legs[16] = _kp(0.55, 0.95, 0.9)
	check(BodyPartModel.is_partial_body(legs), "legs only partial body")
	var lparts := BodyPartModel.present_parts(legs)
	check(lparts.has(BodyPartModel.Part.LEFT_LEG) and lparts.has(BodyPartModel.Part.RIGHT_LEG), "legs detected")
	check(not lparts.has(BodyPartModel.Part.HEAD), "no head in legs-only")
	check(not bool(BodyPartModel.classify(legs)["head_visible"]), "head not visible")
	# Empty keypoints
	var empty: Array = []
	check(BodyPartModel.present_parts(empty).is_empty(), "empty keypoints no parts")
	check(not BodyPartModel.is_partial_body(empty), "empty not partial body")
	check(BodyPartModel.hit_zones(empty).is_empty(), "empty no zones")
	# Low confidence keypoints are ignored
	var low: Array = []
	for i in range(17):
		low.append(_kp(0.5, 0.5, 0.1))
	check(BodyPartModel.present_parts(low).is_empty(), "low confidence ignored")


func _det(bbox: Rect2, conf: float, kps: Array) -> Dictionary:
	return {"bbox": bbox, "confidence": conf, "keypoints": kps}


func test_tracker() -> void:
	suite("tracker")
	var tracker := PersonTracker.new()
	var box := Rect2(0.3, 0.2, 0.2, 0.5)
	var kps := _full_pose()
	# Frame 1: one person
	var tracks := tracker.update([_det(box, 0.9, kps)], 0.05)
	check(tracks.size() == 1, "one track created")
	var tid := int(tracks[0]["track_id"])
	check(int(tracks[0]["state"]) == AtlasConstants.TargetState.DETECTED_HUMAN, "track starts as detected human")
	check(not TargetPolicy.can_target(tracks[0]), "detected human is not targetable")
	# Low confidence detection ignored
	tracker.update([_det(Rect2(0.1, 0.1, 0.2, 0.4), 0.1, kps)], 0.05)
	check(tracker.get_tracking_ids().size() == 1, "low confidence filtered")
	# Frame 2: same person moved slightly -> same ID, smoothed
	var moved := Rect2(0.32, 0.2, 0.2, 0.5)
	tracks = tracker.update([_det(moved, 0.9, kps)], 0.05)
	check(tracks.size() == 1, "still one track")
	check(int(tracks[0]["track_id"]) == tid, "track id persists")
	check(float(tracks[0]["hits"]) == 2, "hits incremented")
	check(tracks[0]["bbox"].position.x < 0.32 and tracks[0]["bbox"].position.x > 0.3, "bbox smoothed between frames")
	# Duplicate detection in same frame suppressed
	tracker.update([_det(Rect2(0.32, 0.2, 0.2, 0.5), 0.8, kps), _det(Rect2(0.33, 0.21, 0.2, 0.5), 0.95, kps)], 0.05)
	check(tracker.get_tracking_ids().size() == 1, "duplicate suppressed")
	# Occlusion: no detections for a few frames keeps the track marked occluded
	tracker.update([], 0.05)
	var occluded_track: Dictionary = tracker.get_track(tid)
	check(bool(occluded_track["occluded"]), "occlusion flagged")
	check(tracker.get_tracking_ids().size() == 1, "track kept during occlusion window")
	# Reacquisition: person reappears near predicted position -> same id
	tracker.update([_det(Rect2(0.33, 0.2, 0.2, 0.5), 0.9, kps)], 0.05)
	check(tracker.get_tracking_ids().size() == 1 and tracker.get_track(tid) != null, "reacquired same track")
	check(not bool(tracker.get_track(tid)["occluded"]), "occlusion cleared on reacquire")
	# Consent binding
	check(not tracker.bind_participant(tid, "player1", false, true, "ALPHA", AtlasConstants.Team.RED), "no binding without consent")
	check(int(tracker.get_track(tid)["state"]) == AtlasConstants.TargetState.DETECTED_HUMAN, "still detected after refused binding")
	check(tracker.bind_participant(tid, "player1", true, true, "ALPHA", AtlasConstants.Team.RED), "binding with consent")
	check(int(tracker.get_track(tid)["state"]) == AtlasConstants.TargetState.ACTIVE_CONSENTED, "bound track active")
	check(TargetPolicy.can_target(tracker.get_track(tid)), "active consented is targetable")
	check(tracker.get_active_targets().size() == 1, "active target list")
	# Consent withdrawn -> human no longer targetable
	tracker.set_participant_consent("player1", false)
	check(int(tracker.get_track(tid)["state"]) == AtlasConstants.TargetState.DETECTED_HUMAN, "consent withdrawn -> detected human")
	check(not TargetPolicy.can_target(tracker.get_track(tid)), "withdrawn consent not targetable")
	# Track expiry after max missed frames
	for i in range(PersonTracker.new().max_missed_frames + 2):
		tracker.update([], 0.05)
	check(tracker.get_tracking_ids().is_empty(), "track removed after max missed frames")
	# bind_nearest_to_player
	var tr2 := PersonTracker.new()
	tr2.update([_det(Rect2(0.1, 0.1, 0.2, 0.5), 0.9, kps), _det(Rect2(0.6, 0.1, 0.2, 0.5), 0.8, kps)], 0.05)
	var bound := tr2.bind_nearest_to_player("p9", "NINE", AtlasConstants.Team.BLUE, true, true)
	check(bound != -1, "bind nearest succeeds")
	check(tr2.get_active_targets().size() == 1, "one active target after bind")
	check(tr2.bind_nearest_to_player("p10", "TEN", AtlasConstants.Team.RED, false, true) == -1, "no bind without consent (nearest)")
	# Second active participant binds the remaining track
	var bound2 := tr2.bind_nearest_to_player("p10", "TEN", AtlasConstants.Team.RED, true, true)
	check(bound2 != -1 and bound2 != bound, "second participant binds other track")
	check(tr2.get_active_targets().size() == 2, "two active targets")
	# participant_left unbinds
	tr2.participant_left("p9")
	check(tr2.get_active_targets().size() == 1, "participant left unbinds")
	# Single participant cannot take two tracks
	var tr3 := PersonTracker.new()
	tr3.update([_det(Rect2(0.1, 0.1, 0.2, 0.5), 0.9, kps), _det(Rect2(0.6, 0.1, 0.2, 0.5), 0.7, kps)], 0.05)
	tr3.bind_nearest_to_player("solo", "SOLO", AtlasConstants.Team.RED, true, true)
	tr3.bind_nearest_to_player("solo", "SOLO", AtlasConstants.Team.RED, true, true)
	check(tr3.get_active_targets().size() == 1, "one track per participant")


func test_target_policy() -> void:
	suite("target policy")
	var kps := _full_pose()
	var detected := {"state": AtlasConstants.TargetState.DETECTED_HUMAN, "player_id": "", "keypoints": kps, "bbox": Rect2(0.35, 0.1, 0.3, 0.85), "occluded": false}
	check(not TargetPolicy.can_target(detected), "detected human never targetable")
	check(not TargetPolicy.should_show_indicator(detected), "no indicator for unregistered human")
	var registered := detected.duplicate()
	registered["state"] = AtlasConstants.TargetState.REGISTERED_PLAYER
	registered["player_id"] = "p1"
	check(not TargetPolicy.can_target(registered), "registered but not active not targetable")
	check(TargetPolicy.should_show_indicator(registered), "indicator for registered player")
	var active := registered.duplicate()
	active["state"] = AtlasConstants.TargetState.ACTIVE_CONSENTED
	check(TargetPolicy.can_target(active), "active consented targetable")
	var occluded := active.duplicate()
	occluded["occluded"] = true
	check(not TargetPolicy.can_target(occluded), "occluded not targetable")
	# Hit zones: head at ~ (0.5, 0.18), torso centre ~ (0.5, 0.40)
	var head_hit := TargetPolicy.hit_test(Vector2(0.5, 0.18), active)
	check(bool(head_hit["hit"]) and bool(head_hit["kill_zone"]), "head hit is kill zone")
	check(approx(TargetPolicy.damage_multiplier(head_hit), 1.0), "kill zone full damage")
	var torso_hit := TargetPolicy.hit_test(Vector2(0.5, 0.40), active)
	check(bool(torso_hit["hit"]) and bool(torso_hit["kill_zone"]), "torso hit is kill zone")
	var hand_hit := TargetPolicy.hit_test(Vector2(0.36, 0.52), active)
	check(bool(hand_hit["hit"]), "hand hit detected")
	if bool(hand_hit["hit"]) and not bool(hand_hit["kill_zone"]):
		check(approx(TargetPolicy.damage_multiplier(hand_hit), 0.7), "limb damage 0.7")
	var miss := TargetPolicy.hit_test(Vector2(0.05, 0.05), active)
	check(not bool(miss["hit"]), "far point misses")
	check(approx(TargetPolicy.damage_multiplier(miss), 0.0), "miss zero damage")
	check(not bool(TargetPolicy.hit_test(Vector2(0.5, 0.18), detected)["hit"]), "cannot hit detected human")
	# Partial body still hittable
	var partial_kps: Array = []
	for i in range(17):
		partial_kps.append(_kp(0, 0, 0.0))
	partial_kps[0] = _kp(0.5, 0.3, 0.9)
	partial_kps[1] = _kp(0.48, 0.28, 0.8)
	partial_kps[2] = _kp(0.52, 0.28, 0.8)
	partial_kps[5] = _kp(0.42, 0.4, 0.9)
	partial_kps[6] = _kp(0.58, 0.4, 0.9)
	var partial_target := active.duplicate()
	partial_target["keypoints"] = partial_kps
	partial_target["bbox"] = Rect2(0.35, 0.2, 0.3, 0.3)
	check(bool(TargetPolicy.hit_test(Vector2(0.5, 0.3), partial_target)["hit"]), "partial body head hittable")


class MockARPlugin:
	extends RefCounted
	var camera_started := false
	var initialized := false

	func initialize_ar() -> int:
		initialized = true
		return AtlasConstants.ARInitResult.OK

	func start_camera() -> bool:
		camera_started = true
		return true

	func stop_camera() -> void:
		camera_started = false

	func get_camera_frame() -> Dictionary:
		return {"available": true, "width": 640, "height": 480, "timestamp_ns": 123, "texture": null, "texture_id": 7}

	func get_device_pose() -> Dictionary:
		return {"valid": true, "position": Vector3(1, 2, 3), "rotation": Quaternion.IDENTITY, "timestamp_ns": 5}

	func get_tracking_state() -> int:
		return AtlasConstants.TrackingState.TRACKING

	func get_detected_planes() -> Array:
		return [{"id": "p1", "pose": Transform3D.IDENTITY, "size": Vector2(2, 2), "type": "horizontal"}]

	func get_camera_intrinsics() -> Dictionary:
		return {"fx": 1000.0, "fy": 1000.0, "cx": 320.0, "cy": 240.0, "width": 640, "height": 480, "image_rotation": 0}

	func get_platform_info() -> Dictionary:
		return {"backend": "mock_arcore", "real_ar": true, "temperature_c": 37.5}

	func get_capabilities() -> Dictionary:
		return {"ar": true, "camera": true, "native_vision": true, "depth": false}


func test_platform_ar() -> void:
	suite("platform ar abstraction")
	for method in ["initialize_ar", "start_camera", "stop_camera", "get_camera_frame", "get_device_pose", "get_tracking_state", "get_detected_planes", "get_camera_intrinsics", "get_platform_info"]:
		check(PlatformAR.has_method(method), "PlatformAR exposes " + method)
	# Simulated backend must never claim AR
	PlatformAR.reset_for_tests(SimulatedARBackend.new("test"))
	var res := PlatformAR.initialize_ar()
	check(res == AtlasConstants.ARInitResult.UNSUPPORTED_DEVICE, "simulated backend reports unsupported")
	check(not PlatformAR.is_real_ar(), "simulated is not real AR")
	check(not PlatformAR.is_ar_available(), "simulated AR not available")
	check(PlatformAR.start_camera() == false, "simulated has no camera")
	check(PlatformAR.get_tracking_state() == AtlasConstants.TrackingState.UNAVAILABLE, "simulated tracking unavailable")
	check(not bool(PlatformAR.get_camera_frame().get("available", false)), "simulated has no camera frame")
	check(PlatformAR.get_detected_planes().is_empty(), "simulated no planes")
	var info := PlatformAR.get_platform_info()
	check(str(info.get("backend", "")) == "simulated_practice", "simulated backend info")
	check(info.has("godot_version") and info.has("game_version"), "platform info has versions")
	# Native backend bridging (mock plugin object simulates the Android/iOS singleton)
	var mock := MockARPlugin.new()
	PlatformAR.reset_for_tests(NativeARBackend.new("MockAR", mock))
	check(PlatformAR.is_real_ar(), "native backend is real AR")
	res = PlatformAR.initialize_ar()
	check(res == AtlasConstants.ARInitResult.OK and mock.initialized, "native initialize_ar called")
	check(PlatformAR.is_ar_available(), "AR available after OK")
	check(PlatformAR.start_camera() and mock.camera_started, "native start_camera")
	var frame := PlatformAR.get_camera_frame()
	check(bool(frame.get("available", false)) and int(frame.get("width", 0)) == 640, "native camera frame")
	var pose := PlatformAR.get_device_pose()
	check(bool(pose.get("valid", false)) and pose["position"] == Vector3(1, 2, 3), "native device pose")
	check(PlatformAR.get_tracking_state() == AtlasConstants.TrackingState.TRACKING, "native tracking state")
	check(PlatformAR.is_tracking(), "is_tracking")
	check(PlatformAR.tracking_state_name() == "TRACKING", "tracking state name")
	check(PlatformAR.get_detected_planes().size() == 1, "native planes")
	check(approx(float(PlatformAR.get_camera_intrinsics()["fx"]), 1000.0), "native intrinsics")
	var ninfo := PlatformAR.get_platform_info()
	check(approx(float(ninfo.get("temperature_c", 0.0)), 37.5), "native temperature passthrough")
	check(bool(PlatformAR.get_capabilities().get("native_vision", false)), "native capabilities")
	PlatformAR.stop_camera()
	check(not mock.camera_started and not PlatformAR.camera_running, "native stop_camera")
	# Restore the real backend for the current platform
	PlatformAR.reset_for_tests(null)
	PlatformAR._setup_backend()


func test_vision_fallback() -> void:
	suite("vision service fallback")
	check(VisionService.has_method("initialize_model") and VisionService.has_method("process_frame") and VisionService.has_method("get_detections") and VisionService.has_method("get_pose_keypoints") and VisionService.has_method("get_tracking_ids") and VisionService.has_method("get_inference_time"), "VisionService API complete")
	VisionService.reset()
	if not VisionService.is_available():
		check(not VisionService.initialize_model(), "no model without native plugin")
		var dets := VisionService.process_frame({"available": false})
		check(dets.is_empty(), "no fake detections without native plugin")
		check(VisionService.get_detections().is_empty(), "get_detections empty")
		check(VisionService.get_pose_keypoints(1).is_empty(), "no keypoints")
		check(VisionService.get_tracking_ids().is_empty(), "no tracking ids")
		check(approx(VisionService.get_inference_time(), 0.0), "no invented inference time")
	check(VisionService.get_model_info().has("available"), "model info shape")
	VisionService.set_target_fps(100.0)
	check(VisionService.target_inference_fps <= 30.0, "target fps clamped high")
	VisionService.set_target_fps(1.0)
	check(VisionService.target_inference_fps >= 5.0, "target fps clamped low")
	VisionService.set_target_fps(20.0)
	VisionService.adapt_to_frame_time(40.0)
	check(VisionService.target_inference_fps < 20.0, "slow frames reduce inference fps")
	VisionService.set_target_fps(20.0)
	VisionService.adapt_to_frame_time(8.0)
	check(VisionService.target_inference_fps >= 20.0, "fast frames allow more inference")
	VisionService.set_target_fps(20.0)


func test_protocol() -> void:
	suite("protocol")
	var encoded := AtlasProtocol.encode("fire", {"seq": 3, "weapon": "rifle"})
	check(encoded.contains("\"t\":\"fire\""), "encode type")
	var decoded := AtlasProtocol.decode(encoded)
	check(bool(decoded["valid"]) and decoded["t"] == "fire" and int(decoded["d"]["seq"]) == 3, "decode roundtrip")
	check(int(decoded["v"]) == AtlasProtocol.VERSION, "protocol version")
	check(not bool(AtlasProtocol.decode("not json")["valid"]), "invalid json rejected")
	check(not bool(AtlasProtocol.decode("[1,2,3]")["valid"]), "non-object rejected")
	check(not bool(AtlasProtocol.decode("{\"x\":1}")["valid"]), "missing type rejected")
	var v := AtlasProtocol.array_to_vec3([1.5, 2.5, -3.0])
	check(v == Vector3(1.5, 2.5, -3.0), "array to vec3")
	check(AtlasProtocol.array_to_vec3("bad", Vector3.ONE) == Vector3.ONE, "vec3 fallback")
	var arr := AtlasProtocol.vec3_to_array(Vector3(1.23456, 0, -2))
	check(arr.size() == 3 and approx(float(arr[0]), 1.235), "vec3 to array rounding")
	check(Net.resolve_url("wss://example.test/ws") == "wss://example.test/ws", "custom url")
	check(Net.resolve_url("").begins_with("ws"), "default url is websocket")


func test_perf() -> void:
	suite("performance governor")
	var snap := PerfGovernor.get_snapshot()
	for key in ["fps", "frame_ms", "ai_inference_ms", "detections", "ram_mb", "latency_ms", "quality_name", "tracking_state"]:
		check(snap.has(key), "snapshot key " + key)
	check(float(snap["render_scale"]) > 0.0, "render scale valid")
	PerfGovernor.apply_quality_settings()
	check(float(PerfGovernor.render_scale) <= SettingsStore.quality_scale() + 0.001, "render scale within quality")
