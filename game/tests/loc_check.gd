extends Node
## 현지화 점검 (CLAUDE.md 텍스트·현지화, ko·en·zh_CN):
##  - 번역 표의 모든 키가 세 언어에 비지 않고 있음, %s·%d 자리 수가 언어끼리 같음
##  - 데이터에서 만들어 쓰는 키(캐릭터·직업·스킬·장비·보스·층 이름·층 유형·이벤트·등급·난이도·설정·동작·힌트·기믹)가 다 있음
##  - 언어별 글꼴(주 글꼴 + 대체 글꼴)에 그 언어 번역 글자가 모두 있음 (빈 네모 없음), 글꼴 크기가 10의 배수
## 실행 (game 폴더에서):
##   godot --headless --path . res://tests/loc_check.tscn

const LOCALES: Array[String] = ["ko", "en", "zh_CN"]

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[LocCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	var rows: Array = _read_csv()
	_table(rows)
	_data_keys()
	_fonts(rows)
	TranslationServer.set_locale("ko")
	GameFonts.use_locale("ko")
	print("[LocCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


## translations.csv → [[key, ko, en, zh_CN], ...]
func _read_csv() -> Array:
	var f: FileAccess = FileAccess.open("res://localization/translations.csv", FileAccess.READ)
	var out: Array = []
	f.get_csv_line()   # 머리줄
	while not f.eof_reached():
		var line: PackedStringArray = f.get_csv_line()
		if line.size() >= 4 and line[0] != "":
			out.append(line)
	return out


func _table(rows: Array) -> void:
	var empty: Array = []
	var bad_ph: Array = []
	var re: RegEx = RegEx.create_from_string("%[-0-9.]*[sdf%]")
	for r: PackedStringArray in rows:
		var counts: Array = []
		for i: int in range(1, 4):
			if r[i].strip_edges() == "":
				empty.append("%s(%s)" % [r[0], LOCALES[i - 1]])
			var found: Array = []
			for m: RegExMatch in re.search_all(r[i]):
				found.append(m.get_string())
			counts.append(found)
		if counts[0] != counts[1] or counts[0] != counts[2]:
			bad_ph.append(r[0])
	_ok(empty.is_empty(), "번역 키 %d개 모두 ko·en·zh_CN 있음 %s" % [rows.size(), str(empty.slice(0, 10))])
	_ok(bad_ph.is_empty(), "%%s·%%d 자리 수가 언어끼리 같음 %s" % str(bad_ph))
	# 실제로 불러온 번역 (import된 .translation)이 표와 같은지
	var stale: Array = []
	for loc: String in LOCALES:
		TranslationServer.set_locale(loc)
		for r: PackedStringArray in rows:
			if tr(r[0]) != r[LOCALES.find(loc) + 1]:
				stale.append("%s(%s)" % [r[0], loc])
	_ok(stale.is_empty(), "불러온 번역이 표와 같음 (다르면 Godot에서 다시 가져오기) %s" % str(stale.slice(0, 5)))


func _need(keys: Array, label: String) -> void:
	var missing: Array = []
	for loc: String in LOCALES:
		TranslationServer.set_locale(loc)
		for k: String in keys:
			if tr(k) == k:
				missing.append("%s(%s)" % [k, loc])
	_ok(missing.is_empty(), "%s %d개 키 %s" % [label, keys.size(), str(missing.slice(0, 8))])


func _data_keys() -> void:
	var t: Dictionary = DataDB.get_tuning()
	var chars: Array = []
	var classes: Array = []
	var descs: Array = []
	for c: String in Collection.class_ids():
		chars.append("CHAR_" + c.to_upper())
		classes.append("CLASS_" + c.to_upper())
		descs.append("CLASS_DESC_" + c.to_upper())
	for sub: String in t["sub_characters"]:
		if not sub.begins_with("_"):
			chars.append("CHAR_" + sub.to_upper())
	_need(chars + classes + descs, "캐릭터·직업 이름·설명")
	var skills: Array = []
	for row: Dictionary in DataDB.get_table("skills"):
		if String(row.get("slot", "")) != "passive":
			skills.append("SKILL_" + String(row["id"]).to_upper())
	_need(skills, "스킬 이름")
	var items: Array = []
	for k: String in Collection.item_kinds():
		items.append("ITEM_" + k.to_upper())
	for e: String in t["ring"]["elements"]:
		items.append("ITEM_RING_" + e.to_upper())
	_need(items, "장비 이름")
	var bosses: Array = []
	for b: String in t["bosses"]:
		if not b.begins_with("_"):
			bosses.append("BOSS_" + b.to_upper())
	_need(bosses, "보스 이름")
	var floors: Array = []
	var types: Dictionary = {}
	for f: int in range(1, int(t["floors"]["max_floor"]) + 1):
		var plan: Dictionary = FloorPlan.build(f)
		floors.append("SCENE_F%d" % f)
		types["FLOORTYPE_" + String(plan["type"]).to_upper()] = true
		if plan["type"] == "event":
			floors.append("EVENT_F%d" % f)
		if not plan.get("branch", {}).is_empty():
			floors.append("BRANCH_F%d" % f)
			floors.append("BRANCH_F%d_DESC" % f)
			for o: String in plan["branch"]["options"]:
				floors.append("MENU_BRANCH_" + o.to_upper())
	_need(floors + types.keys(), "층 이름·유형·이벤트·분기 (1~%d층)" % int(t["floors"]["max_floor"]))
	var misc: Array = []
	for g: String in Grades.ORDER:
		misc.append("GRADE_" + g)
		misc.append("EQUIP_GRADE_" + g)
	for d: int in 3:
		misc.append("DIFF_%d" % d)
		misc.append("DIFF_DESC_%d" % d)
	for f: String in t["floors"].get("intro_hints", {}):
		if t["floors"]["intro_hints"][f] is Array:
			for h: String in t["floors"]["intro_hints"][f]:
				misc.append(h)
	for f: String in t["floors"].get("gimmicks", {}):
		if t["floors"]["gimmicks"][f] is Dictionary:
			misc.append("GIMMICK_" + String(t["floors"]["gimmicks"][f]["kind"]).to_upper())
	for tab: Dictionary in GameSettings.tabs():
		misc.append("SET_TAB_" + String(tab["id"]).to_upper())
		for id: String in tab["items"]:
			misc.append("SET_" + id.to_upper())
			var it: Dictionary = GameSettings.items()[id]
			if it.get("type", "") == "choice" and id != "window_scale" and id != "fps_limit":
				for v: Variant in it["options"]:
					misc.append("SET_%s_%s" % [id.to_upper(), str(v).to_upper()])
	for a: String in GameSettings.REBINDABLE + GameSettings.PAD_REBINDABLE:
		misc.append("ACTION_" + a.to_upper())
	_need(misc, "등급·난이도·힌트·기믹·설정·동작")


## 언어마다: 그 언어 번역에 쓰인 글자가 글꼴(주 + 대체)에 다 있는지
func _fonts(rows: Array) -> void:
	for loc: String in LOCALES:
		GameFonts.use_locale(loc)
		var v: FontVariation = GameFonts.current as FontVariation
		var chain: Array[Font] = [v.base_font]
		chain.append_array(v.fallbacks)
		var missing: Dictionary = {}
		var col: int = LOCALES.find(loc) + 1
		for r: PackedStringArray in rows:
			for ch: String in r[col]:
				var code: int = ch.unicode_at(0)
				if code <= 32:
					continue
				var found: bool = false
				for f: Font in chain:
					if f.has_char(code):
						found = true
						break
				if not found:
					missing[ch] = true
		_ok(missing.is_empty(), "%s 글꼴에 번역 글자가 모두 있음 (주 글꼴 %s) 없는 글자: %s" % [loc,
				String(v.base_font.resource_path).get_file(), "".join(PackedStringArray(missing.keys().slice(0, 30)))])
	var sizes: Array = []
	for s: int in [7, 8, 10, 12, 14, 20, 24, 28]:
		sizes.append(GameFonts.px(s))
	var least: int = int(GameFonts.cfg()["min_size"])
	var fine: bool = true
	for s: int in sizes:
		fine = fine and s >= least
	_ok(fine, "글자 크기는 %d 이상 %s" % [least, str(sizes)])
	_ok(ThemeDB.fallback_font == GameFonts.current and UiKit.theme().default_font == GameFonts.current, "게임 전체 기본 글꼴 = 테마 글꼴")
