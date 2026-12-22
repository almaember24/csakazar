@tool
extends EditorPlugin
## Godot Android plugin v2 packaging for the ATLAS AR ARCore plugin.
## The AAR binaries live in res://addons/android_ar/bin/{debug,release}/.
## Build them from native/android/arcore_plugin (see documentation/ANDROID_BUILD.md).

var export_plugin: AndroidExportPlugin


func _enter_tree() -> void:
	export_plugin = AndroidExportPlugin.new()
	export_plugin.plugin_name = "AtlasARCore"
	export_plugin.libs_base_dir = "android_ar"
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
		var res_path := "res://addons/" + aar
		if FileAccess.file_exists(res_path):
			return PackedStringArray([aar])
		# Fall back to the other build type if only one was built.
		var other_dir := "debug" if dir == "release" else "release"
		var other := "%s/bin/%s/%s.aar" % [libs_base_dir, other_dir, plugin_name]
		if FileAccess.file_exists("res://addons/" + other):
			return PackedStringArray([other])
		return PackedStringArray()

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		# Local AARs do not carry transitive Maven dependencies, so declare them here.
		return PackedStringArray([
			"com.google.ar:core:1.42.0",
			"androidx.core:core-ktx:1.12.0",
			"androidx.activity:activity-ktx:1.8.2",
		])

	func _get_android_manifest_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
		# Camera permission and ARCore feature (also declared in the AAR manifest).
		return """    <uses-permission android:name="android.permission.CAMERA" />
    <uses-feature android:name="android.hardware.camera.ar" android:required="false" />
"""
