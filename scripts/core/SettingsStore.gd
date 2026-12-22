extends Node
## Persistent settings (user://settings.cfg). Autoload: SettingsStore.

signal settings_changed

const CONFIG_PATH := "user://settings.cfg"
const DEFAULTS := {
	"quality": 2,                 # 0 low, 1 medium, 2 high, 3 ultra
	"dynamic_resolution": true,
	"master_volume": 0.9,
	"sfx_volume": 1.0,
	"music_volume": 0.6,
	"haptics": true,
	"look_sensitivity": 1.0,
	"inference_fps": 20,
	"server_url": "",
	"show_perf_overlay": false,
	"player_name": "RECRUIT",
	"left_handed": false,
}

var values: Dictionary = {}


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	values = DEFAULTS.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		for key in DEFAULTS.keys():
			if cfg.has_section_key("settings", key):
				var loaded: Variant = cfg.get_value("settings", key)
				if typeof(loaded) == typeof(DEFAULTS[key]):
					values[key] = loaded
	settings_changed.emit()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for key in values.keys():
		cfg.set_value("settings", key, values[key])
	cfg.save(CONFIG_PATH)


func get_value(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


func set_value(key: String, value: Variant) -> void:
	values[key] = value
	save_settings()
	settings_changed.emit()


func quality_scale() -> float:
	## Render scale base for each quality level.
	match int(get_value("quality")):
		0:
			return 0.6
		1:
			return 0.8
		2:
			return 1.0
		_:
			return 1.0


func quality_name() -> String:
	return ["LOW", "MEDIUM", "HIGH", "ULTRA"][clampi(int(get_value("quality")), 0, 3)]
