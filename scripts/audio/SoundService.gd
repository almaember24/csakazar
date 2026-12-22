extends Node
## Audio manager. Autoload: Sound.
## Pools AudioStreamPlayers, maps sound IDs to WAV assets in res://assets/audio,
## applies volume settings and plays UI, weapon, hit, shield, elimination,
## ambient and match sounds.

const AUDIO_DIR := "res://assets/audio/"
const POOL_SIZE := 12

const SOUND_FILES := {
	"laser_rifle": "laser_rifle.wav",
	"laser_rapid": "laser_rapid.wav",
	"laser_cannon": "laser_cannon.wav",
	"laser_precision": "laser_precision.wav",
	"laser_experimental": "laser_experimental.wav",
	"reload_rifle": "reload_rifle.wav",
	"reload_rapid": "reload_rapid.wav",
	"reload_cannon": "reload_cannon.wav",
	"reload_precision": "reload_precision.wav",
	"reload_experimental": "reload_experimental.wav",
	"hit": "hit.wav",
	"shield_hit": "shield_hit.wav",
	"shield_break": "shield_break.wav",
	"elimination": "elimination.wav",
	"ui_click": "ui_click.wav",
	"ui_back": "ui_back.wav",
	"ui_confirm": "ui_confirm.wav",
	"match_start": "match_start.wav",
	"match_end": "match_end.wav",
	"ambient": "ambient.wav",
	"respawn": "respawn.wav",
	"dry_fire": "dry_fire.wav",
	"hitmarker": "hitmarker.wav",
}

var _streams: Dictionary = {}
var _players: Array = []
var _next_player: int = 0
var _ambient_player: AudioStreamPlayer = null
var _last_played: Dictionary = {}
var muted: bool = false
var play_count: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.bus = "Master"
	add_child(_ambient_player)
	_load_streams()


func _load_streams() -> void:
	for id in SOUND_FILES.keys():
		var path: String = AUDIO_DIR + SOUND_FILES[id]
		if ResourceLoader.exists(path):
			var stream: Resource = load(path)
			if stream != null:
				_streams[id] = stream


func has_sound(id: String) -> bool:
	return _streams.has(id)


func play(id: String, volume_db: float = 0.0, pitch: float = 1.0, min_interval_ms: int = 30) -> AudioStreamPlayer:
	## Plays a sound from the pool. Returns the player used, or null.
	var now := Time.get_ticks_msec()
	if _last_played.has(id) and now - int(_last_played[id]) < min_interval_ms:
		return null
	_last_played[id] = now
	if not _streams.has(id):
		return null
	var sfx_scale := float(SettingsStore.get_value("sfx_volume")) * float(SettingsStore.get_value("master_volume"))
	if muted or sfx_scale <= 0.001:
		return null
	var player: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % POOL_SIZE
	player.stream = _streams[id]
	player.volume_db = volume_db + linear_to_db(clampf(sfx_scale, 0.001, 1.0))
	player.pitch_scale = pitch
	player.play()
	play_count += 1
	return player


func play_ui(kind: String = "ui_click") -> void:
	play(kind, -6.0, 1.0, 40)


func play_weapon(weapon_id: String) -> void:
	var w := WeaponDB.get_weapon(weapon_id)
	var pitch := 1.0 + randf_range(-0.04, 0.04)
	play(str(w["fire_sound"]), -2.0, pitch, 20)


func play_reload(weapon_id: String) -> void:
	var w := WeaponDB.get_weapon(weapon_id)
	play(str(w["reload_sound"]), -4.0, 1.0, 100)


func start_ambient() -> void:
	if not _streams.has("ambient") or _ambient_player.playing:
		return
	var music_scale := float(SettingsStore.get_value("music_volume")) * float(SettingsStore.get_value("master_volume"))
	if music_scale <= 0.001 or muted:
		return
	_ambient_player.stream = _streams["ambient"]
	_ambient_player.volume_db = linear_to_db(clampf(0.5 * music_scale, 0.001, 1.0))
	_ambient_player.play()


func stop_ambient() -> void:
	_ambient_player.stop()
