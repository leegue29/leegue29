extends Node
## 게임 데이터 저장소 (자동 로드: DataDB)
## res://data/ 의 CSV(tools/xlsx_to_data.py가 만든 것)를 읽어 표 이름별로 보관한다.
## 첫 줄은 열 이름, 나머지 줄은 행. 값은 모두 문자열로 보관하고 쓰는 쪽에서 변환한다.

const DATA_DIR: String = "res://data/"

var _tables: Dictionary = {}  # 표 이름(String) -> Array[Dictionary]


func _ready() -> void:
	_load_all()
	print("[DataDB] 표 %d개 불러옴" % _tables.size())


func _load_all() -> void:
	var dir: DirAccess = DirAccess.open(DATA_DIR)
	if dir == null:
		push_warning("[DataDB] data 폴더를 열 수 없음: %s" % DATA_DIR)
		return
	for file_name: String in dir.get_files():
		if file_name.get_extension() == "csv":
			_tables[file_name.get_basename()] = _read_csv(DATA_DIR + file_name)


func _read_csv(path: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[DataDB] 파일을 열 수 없음: %s" % path)
		return rows
	var header: PackedStringArray = file.get_csv_line()
	while not file.eof_reached():
		var line: PackedStringArray = file.get_csv_line()
		if line.size() == 1 and line[0] == "":
			continue  # 빈 줄
		var row: Dictionary = {}
		for i: int in header.size():
			row[header[i]] = line[i] if i < line.size() else ""
		rows.append(row)
	return rows


func has_table(table_name: String) -> bool:
	return _tables.has(table_name)


func get_table(table_name: String) -> Array[Dictionary]:
	if not _tables.has(table_name):
		push_error("[DataDB] 없는 표: %s" % table_name)
		return []
	return _tables[table_name]


func get_table_names() -> Array:
	return _tables.keys()
