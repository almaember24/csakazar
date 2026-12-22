@tool
extends EditorPlugin
## Godot Android plugin v2 packaging for the ATLAS AR TFLite vision plugin.
## The AAR binaries live in res://addons/android_ai/bin/{debug,release}/.

var export_plugin: AndroidExportPlugin


func _enter_tree() -> void:
	export_plugin = AndroidExportPlugin.new()
	export_plugin.plugin_name = "AtlasVision"
	export_plugin.libs_base_dir = "android_ai"
	add_export_plugin(export_plugin)


func _exit_tree() -> void:
	remove_export_plugin(export_plugin)
	export_plugin = null


class AndroidExportPlugin extends EditorExportPlugin:
	var plugin_name: String
	var libs_base_dir: String

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_name() -> String:
		return plugin_name

	func _get_android_libraries(_platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		var dir := "release"
		if debug:
			dir = "debug"
		var aar := "%s/bin/%s/%s.aar" % [libs_base_dir, dir, plugin_name]
		if FileAccess.file_exists("res://addons/" + aar):
			return PackedStringArray([aar])
		var other_dir := "debug" if dir == "release" else "release"
		var other := "%s/bin/%s/%s.aar" % [libs_base_dir, other_dir, plugin_name]
		if FileAccess.file_exists("res://addons/" + other):
			return PackedStringArray([other])
		return PackedStringArray()

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		# Local AARs do not carry transitive Maven dependencies, so declare them here.
		return PackedStringArray([
			"org.tensorflow:tensorflow-lite:2.14.0",
			"org.tensorflow:tensorflow-lite-gpu:2.14.0",
		])
