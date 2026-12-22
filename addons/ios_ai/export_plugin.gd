@tool
extends EditorPlugin
## iOS note for the ATLAS AR Core ML vision plugin.
## Build AtlasVision.xcframework on macOS (native/ios/build_ios_plugins.sh), then
## copy addons/ios_ai/AtlasVision.gdip + AtlasVision.xcframework into res://ios/plugins/
## and enable "AtlasVision" in the iOS export preset (Options > Plugins).

func _enter_tree() -> void:
	var xcf := "res://addons/ios_ai/AtlasVision.xcframework"
	if FileAccess.file_exists("res://addons/ios_ai/AtlasVision.gdip") and not DirAccess.dir_exists_absolute(xcf):
		print("[ATLAS AR] iOS vision plugin config found, but AtlasVision.xcframework is not built yet. See documentation/IOS_BUILD.md.")
