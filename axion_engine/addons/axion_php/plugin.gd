@tool
extends EditorPlugin

var exporter: AxionExport


func _enter_tree() -> void:
	exporter = AxionExport.new()
	add_export_plugin(exporter)


func _exit_tree() -> void:
	remove_export_plugin(exporter)
	exporter = null


class AxionExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "AxionPhp"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["axion_php/bin/axion_php.aar"])
