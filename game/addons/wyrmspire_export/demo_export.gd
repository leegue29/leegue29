@tool
extends EditorExportPlugin
## 기능 태그 demo로 내보낼 때(Windows 체험판): data/*.csv·config/prototype_tuning.json·assets/sprite_meta.json을 체험판 범위로 줄여서 넣음

const TUNING_PATH: String = "res://config/prototype_tuning.json"
const DATA_DIR: String = "res://data/"
const SPRITE_META: String = "res://assets/sprite_meta.json"
const HD_META: String = "res://assets/hd/hd_meta.json"   # 새 고해상도 그림 정보 (키는 옛 그림과 같음)

var _demo: bool = false
var _max_floor: int = 10
var _first_floor: Dictionary = {}
var _exclude: PackedStringArray = []


func _get_name() -> String:
	return "WyrmspireDemoStrip"


func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	_demo = features.has("demo")
	if not _demo:
		return
	var t: Variant = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	_max_floor = DemoStrip.demo_max_floor(t) if t is Dictionary else 10
	var tables: Dictionary = {}
	for f: String in DirAccess.get_files_at(DATA_DIR):
		if f.begins_with("monsters_tier") and f.get_extension() == "csv":
			tables[f.get_basename()] = DemoStrip.read_csv(DATA_DIR + f)["rows"]
	_first_floor = DemoStrip.first_floor_map(tables)
	_exclude = get_export_preset().get_exclude_filter().split(",") if get_export_preset() != null else PackedStringArray()
	print("[DemoExport] 체험판: %d층까지만 남김" % _max_floor)


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if not _demo:
		return
	if path == TUNING_PATH:
		var t: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (t is Dictionary):
			return
		var n: int = DemoStrip.strip_tuning(t, _max_floor, _first_floor)
		skip()
		add_file(path, JSON.stringify(t, "\t").to_utf8_buffer(), false)
		print("[DemoExport] %s: %d개 항목 뺌" % [path, n])
	elif path == SPRITE_META or path == HD_META:
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (meta is Dictionary):
			return
		var n: int = DemoStrip.strip_sprite_meta(meta, _exclude)
		skip()
		add_file(path, JSON.stringify(meta, " ").to_utf8_buffer(), false)
		print("[DemoExport] %s: 빠진 그림 %d개 정보 뺌" % [path, n])
	elif path.begins_with(DATA_DIR) and path.get_extension() == "csv":
		var csv: Dictionary = DemoStrip.read_csv(path)
		var rows: Array[Dictionary] = csv["rows"]
		var kept: Array[Dictionary] = DemoStrip.strip_rows(path.get_file().get_basename(), rows, _max_floor)
		if kept.size() == rows.size():
			return
		skip()
		add_file(path, DemoStrip.write_csv(csv["header"], kept).to_utf8_buffer(), false)
		print("[DemoExport] %s: %d줄 → %d줄" % [path, rows.size(), kept.size()])
