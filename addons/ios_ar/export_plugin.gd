@tool
extends EditorPlugin
## iOS note for the ATLAS AR ARKit plugin.
## Godot detects iOS plugins from .gdip files in res://ios/plugins together with
## the built .xcframework binaries (AtlasARKit.gdip + AtlasARKit.xcframework).
## On a Mac, run native/ios/build_ios_plugins.sh, then copy the outputs of
## addons/ios_ar/ (AtlasARKit.gdip + AtlasARKit.xcframework) into res://ios/plugins/
## and enable "AtlasARKit" in the iOS export preset (Options > Plugins).

func _enter_tree() -> void:
	var gdip := "res://addons/ios_ar/AtlasARKit.gdip"
	var xcf := "res://addons/ios_ar/AtlasARKit.xcframework"
	if FileAccess.file_exists(gdip) and not DirAccess.dir_exists_absolute(xcf):
		print("[ATLAS AR] iOS ARKit plugin config found, but AtlasARKit.xcframework is not built yet. See documentation/IOS_BUILD.md.")
