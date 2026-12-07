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


## key_col 열의 값이 key인 첫 행. 없으면 빈 Dictionary.
func get_row(table_name: String, key_col: String, key: String) -> Dictionary:
	for row: Dictionary in get_table(table_name):
		if str(row.get(key_col, "")) == key:
			return row
	push_error("[DataDB] %s 표에서 %s=%s 행을 찾지 못함" % [table_name, key_col, key])
	return {}


## 1~5티어 몬스터 표를 모두 뒤져 번호로 찾음.
## 표에 없는 특수 몬스터(39층 배신한 영주 등)는 조절값 monsters[id].row
func get_monster(monster_id: String) -> Dictionary:
	for i: int in range(1, 6):
		for row: Dictionary in get_table("monsters_tier%d" % i):
			if row.get("id", "") == monster_id:
				return row
	var special: Dictionary = get_tuning()["monsters"].get(monster_id, {})
	if special.has("row"):
		return special["row"]
	push_error("[DataDB] 몬스터 #%s 없음" % monster_id)
	return {}


# ---------------------------------------------------------------- 전직 (전직기획 v1)

## 기본 직업의 전직 갈래 2개 (class_advance 표, A·B 순서)
func get_advances_for_class(class_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in get_table("class_advance"):
		if row.get("class", "") == class_id:
			out.append(row)
	return out


## 전직 id(blademaster 등)의 갈래 행. 없으면 빈 Dictionary
func get_advance(advance_id: String) -> Dictionary:
	return get_row("class_advance", "id", advance_id)


## 전직 id의 상위 스킬·필살기·패시브·기본 공격 행들 (advance_skills 표)
func get_advance_skills(advance_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in get_table("advance_skills"):
		if row.get("advance", "") == advance_id:
			out.append(row)
	return out


## 전직 규칙 값 (advance_rules 표, 문자열). 없으면 default
func get_advance_rule(item: String, default: String = "") -> String:
	for row: Dictionary in get_table("advance_rules"):
		if row.get("item", "") == item:
			return str(row.get("value", default))
	return default


# ---------------------------------------------------------------- 프로토타입 조절값

const TUNING_PATH: String = "res://config/prototype_tuning.json"
var _tuning: Dictionary = {}


## config/prototype_tuning.json (xlsx에 아직 없는 조절값)
func get_tuning() -> Dictionary:
	if _tuning.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
		if parsed is Dictionary:
			_tuning = parsed
			Demo.apply(_tuning)   # 체험판이면 층 수 등을 데모 값으로
		else:
			push_error("[DataDB] 조절값 파일을 읽지 못함: %s" % TUNING_PATH)
	return _tuning


# ---------------------------------------------------------------- 값 해석 도우미

## "30 / 30 / 40 / 60%" -> [0.3, 0.3, 0.4, 0.6], "120%" -> [1.2]
static func parse_percent_list(text: String) -> Array[float]:
	var out: Array[float] = []
	var regex: RegEx = RegEx.create_from_string("[0-9]+(\\.[0-9]+)?")
	for m: RegExMatch in regex.search_all(text):
		out.append(float(m.get_string()) / 100.0)
	return out


## "×1.8" -> 1.8, "95%" -> 0.95, 숫자가 없으면 default
static func parse_multiplier(text: String, default: float = 1.0) -> float:
	var regex: RegEx = RegEx.create_from_string("[0-9]+(\\.[0-9]+)?")
	var m: RegExMatch = regex.search(text)
	if m == null:
		return default
	var value: float = float(m.get_string())
	return value / 100.0 if text.contains("%") else value


## "1,000 금화" -> 1000, "+3" -> 3, "300 × 섹터 번호" -> 300 (첫 숫자, 천 단위 쉼표 무시). 없으면 default
static func parse_amount(text: String, default: float) -> float:
	var regex: RegEx = RegEx.create_from_string("[0-9][0-9,]*(\\.[0-9]+)?")
	var m: RegExMatch = regex.search(text)
	return float(m.get_string().replace(",", "")) if m != null else default


## "C·일반 200 / B·고급 600 / A·희귀 2,000" -> {C: 200, B: 600, A: 2000}
static func parse_grade_prices(text: String) -> Dictionary:
	var out: Dictionary = {}
	var regex: RegEx = RegEx.create_from_string("(SSS|SS|S|A|B|C)·[^0-9]*?([0-9][0-9,]*)")
	for m: RegExMatch in regex.search_all(text):
		out[m.get_string(1)] = int(m.get_string(2).replace(",", ""))
	return out


## "무적 0.25초, 쿨타임 0.8초" 같은 글에서 n번째 숫자
static func parse_number_at(text: String, index: int, default: float) -> float:
	var regex: RegEx = RegEx.create_from_string("[0-9]+(\\.[0-9]+)?")
	var found: Array[RegExMatch] = regex.search_all(text)
	return float(found[index].get_string()) if index < found.size() else default
