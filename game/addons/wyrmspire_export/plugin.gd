@tool
extends EditorPlugin
## 내보내기 확장 등록만 함. 실제 일은 demo_export.gd

var _export: EditorExportPlugin


func _enter_tree() -> void:
	_export = preload("res://addons/wyrmspire_export/demo_export.gd").new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null
