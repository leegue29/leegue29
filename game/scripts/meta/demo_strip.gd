class_name DemoStrip
extends RefCounted
## 체험판에서 11층 이후 데이터 빼기 (2026-11-27 플레이 테스트 3-3).
## 체험판 내보내기(addons/wyrmspire_export)가 data/*.csv와 config/prototype_tuning.json을 이 규칙으로 줄여서 넣음.
## 원본 파일은 그대로. 자동 로드를 쓰지 않는 순수 함수라 에디터(내보내기)와 테스트에서 같이 씀.
## - CSV: floor·first_floor 칸이 max_floor보다 큰 줄, sectors는 그 섹터 다음 줄
## - tuning: floors의 층 번호 키(campfires·events·objects·gimmicks 등), 다음 섹터 배경,
##   그 층 이후 보스(bosses.floor)·몬스터(monsters 번호 = 첫 층, 이름 키는 그림 번호), floors.max_floor = 체험판 층 수

const FLOOR_COLUMNS: Array[String] = ["floor", "first_floor"]
const FLOOR_KEYED: Array[String] = ["campfires", "events", "intro_guest", "intro_hints", "branches", "objects", "gimmicks", "weather"]
const FLOORS_PER_SECTOR: int = 20


static func demo_max_floor(tuning: Dictionary) -> int:
	return int(tuning.get("demo", {}).get("max_floor", 10))


static func last_sector(max_floor: int) -> int:
	return int(ceil(float(max_floor) / FLOORS_PER_SECTOR))


## 표 한 개: 남길 줄만
static func strip_rows(table: String, rows: Array[Dictionary], max_floor: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in rows:
		if _row_allowed(table, row, max_floor):
			out.append(row)
	return out


static func _row_allowed(table: String, row: Dictionary, max_floor: int) -> bool:
	for col: String in FLOOR_COLUMNS:
		if row.has(col) and String(row[col]).is_valid_int() and int(row[col]) > max_floor:
			return false
	if table == "sectors" and not row.is_empty():
		var first: String = String(row.values()[0])
		if first.is_valid_int() and int(first) > last_sector(max_floor):
			return false
	return true


## 몬스터 번호 → 첫 층 (monsters_tier* 표에서)
static func first_floor_map(tables: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for name: String in tables:
		if String(name).begins_with("monsters_tier"):
			for row: Dictionary in tables[name]:
				out[String(row.get("id", ""))] = int(row.get("first_floor", 0))
	return out


## tuning을 그 자리에서 줄임. 돌려줌: 뺀 항목 수
static func strip_tuning(t: Dictionary, max_floor: int, first_floor: Dictionary) -> int:
	var removed: int = 0
	var floors: Dictionary = t.get("floors", {})
	for key: String in FLOOR_KEYED:
		if floors.get(key) is Dictionary:
			removed += _drop_number_keys(floors[key], max_floor)
	if floors.get("backgrounds") is Dictionary:
		removed += _drop_number_keys(floors["backgrounds"], last_sector(max_floor))
	floors["max_floor"] = max_floor
	var bosses: Dictionary = t.get("bosses", {})
	var gone_bosses: Array[String] = []
	for id: String in bosses.keys():
		if bosses[id] is Dictionary and int(bosses[id].get("floor", 0)) > max_floor:
			bosses.erase(id)
			gone_bosses.append(id)
			removed += 1
	# 다른 표에 보스 이름을 키로 둔 값 (balance.boss_mult 등)도 뺌
	removed += _drop_keys_deep(t, gone_bosses)
	var monsters: Dictionary = t.get("monsters", {})
	var tex_re: RegEx = RegEx.create_from_string("mob_([0-9]+)")
	for id: String in monsters.keys():
		if id.begins_with("_") or not (monsters[id] is Dictionary):
			continue
		var first: int = int(first_floor.get(id, 0))
		if not id.is_valid_int():
			var m: RegExMatch = tex_re.search(String(monsters[id].get("texture", "")))
			first = int(m.get_string(1)) if m != null else 0
		if first > max_floor:
			monsters.erase(id)
			removed += 1
	return removed


static func _drop_keys_deep(v: Variant, keys: Array[String]) -> int:
	var n: int = 0
	if v is Dictionary:
		for k: Variant in v.keys():
			if keys.has(String(k)):
				v.erase(k)
				n += 1
			else:
				n += _drop_keys_deep(v[k], keys)
	elif v is Array:
		for e: Variant in v:
			n += _drop_keys_deep(e, keys)
	return n


## assets/sprite_meta.json: 내보내기에서 빠지는 그림(exclude 패턴에 걸리는 assets/<키>.png)의 정보도 뺌
static func strip_sprite_meta(meta: Dictionary, exclude_patterns: PackedStringArray) -> int:
	var n: int = 0
	for key: String in meta.keys():
		var file: String = "assets/%s.png" % key
		for pat: String in exclude_patterns:
			if pat.strip_edges() != "" and file.match(pat.strip_edges()):
				meta.erase(key)
				n += 1
				break
	return n


static func _drop_number_keys(d: Dictionary, limit: int) -> int:
	var n: int = 0
	for k: Variant in d.keys():
		if String(k).is_valid_int() and int(k) > limit:
			d.erase(k)
			n += 1
	return n


# ---------------------------------------------------------------- CSV 읽기·쓰기 (내보내기용)

static func read_csv(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"header": PackedStringArray(), "rows": [] as Array[Dictionary]}
	var header: PackedStringArray = f.get_csv_line()
	var rows: Array[Dictionary] = []
	while not f.eof_reached():
		var line: PackedStringArray = f.get_csv_line()
		if line.size() == 1 and line[0] == "":
			continue
		var row: Dictionary = {}
		for i: int in header.size():
			row[header[i]] = line[i] if i < line.size() else ""
		rows.append(row)
	return {"header": header, "rows": rows}


static func write_csv(header: PackedStringArray, rows: Array[Dictionary]) -> String:
	var lines: PackedStringArray = [_csv_line(Array(header))]
	for row: Dictionary in rows:
		var cells: Array = []
		for h: String in header:
			cells.append(String(row.get(h, "")))
		lines.append(_csv_line(cells))
	return "\n".join(lines) + "\n"


static func _csv_line(cells: Array) -> String:
	var out: PackedStringArray = []
	for c: Variant in cells:
		var s: String = String(c)
		if s.contains(",") or s.contains("\"") or s.contains("\n"):
			s = "\"" + s.replace("\"", "\"\"") + "\""
		out.append(s)
	return ",".join(out)


## 테스트용: 지금 불러온 DataDB를 체험판 내보내기와 똑같이 줄임 (Demo.forced와 같이 써서 1~10층을 실제로 돌려 봄)
static func apply_to_db(db: Node) -> int:
	var tuning: Dictionary = db.get_tuning()
	var max_floor: int = demo_max_floor(tuning)
	var ff: Dictionary = first_floor_map(db._tables)
	var removed: int = 0
	for name: String in db._tables.keys():
		var rows: Array[Dictionary] = db._tables[name]
		var kept: Array[Dictionary] = strip_rows(name, rows, max_floor)
		removed += rows.size() - kept.size()
		db._tables[name] = kept
	return removed + strip_tuning(tuning, max_floor, ff)
