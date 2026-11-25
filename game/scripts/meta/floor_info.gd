class_name FloorInfo
extends RefCounted
## 출진 전 층 정보 (기획서 2-7 '층 정보 화면'): 그 층 주력 몬스터의 속성·약점과 추천 직업.
## - 몬스터: FloorPlan.available_monsters(그 층에 나올 수 있는 몬) 중 이번 층 새 몬을 앞에, 표시 수는 tuning floor_info.max_monsters
## - 추천 직업·이유: data/sortie_recommend.csv (기획서 2-7 표), 이유 글은 번역 키 INFO_REASON_S<섹터>
## - 보스 층이면 보스 속성·약점도


## 보스 속성·약점 {element, weakness}: 정예는 원본 몬, 나머지는 보스 표 (Boss.setup과 같은 규칙)
static func boss_element(boss_id: String) -> Dictionary:
	var bcfg: Dictionary = DataDB.get_tuning()["bosses"].get(boss_id, {})
	if bcfg.is_empty():
		return {"element": "physical", "weakness": ""}
	var category: String = String(bcfg.get("category", ""))
	var src: Dictionary = {}
	if category == "elite_boss":
		src = DataDB.get_monster(String(bcfg["source"]))
	else:
		var table: String = {"midboss": "midbosses", "dragon_sub": "dragon_subbosses", "dragon": "dragons"}.get(category, "")
		if table != "":
			src = DataDB.get_row(table, "floor", str(int(bcfg["floor"])))
	return {"element": String(src.get("element", "physical")), "weakness": String(src.get("weakness", ""))}


## 돌려줌: {floor, sector, monsters: [{id, element, weakness, new}], elements: [[속성, 수], ...] (많은 순),
##          weak: [[약점, 수], ...], recommend: [직업 id], reason_key, boss_id, boss: {element, weakness}}
static func compute(floor_num: int) -> Dictionary:
	var plan: Dictionary = FloorPlan.build(floor_num)
	var news: Array = plan["new_monsters"]
	var training: Array = DataDB.get_tuning()["floors"]["intro_training"]
	var ids: Array[String] = []
	for id: Variant in news:
		if not training.has(String(id)) and not ids.has(String(id)):
			ids.append(String(id))
	var pool: Array[String] = plan["pool"]
	for i: int in range(pool.size() - 1, -1, -1):   # 최근에 나온 몬부터
		if not ids.has(pool[i]):
			ids.append(pool[i])
	var max_n: int = int(_cfg().get("max_monsters", 5))
	var monsters: Array = []
	var elem_count: Dictionary = {}
	var weak_count: Dictionary = {}
	for id: String in ids:
		var row: Dictionary = DataDB.get_monster(id)
		var el: String = String(row.get("element", "physical"))
		var wk: String = String(row.get("weakness", ""))
		elem_count[el] = int(elem_count.get(el, 0)) + 1
		for w: String in wk.split("|", false):
			if w != "none":
				weak_count[w] = int(weak_count.get(w, 0)) + 1
		if monsters.size() < max_n:
			monsters.append({"id": id, "element": el, "weakness": wk, "new": news.has(id)})
	var sector: int = int(plan["sector"])
	var rec: Dictionary = recommend(sector)
	var out: Dictionary = {"floor": floor_num, "sector": sector, "monsters": monsters,
			"elements": _ranked(elem_count), "weak": _ranked(weak_count),
			"recommend": rec["classes"], "reason_key": "INFO_REASON_S%d" % sector,
			"boss_id": String(plan["boss_id"]), "boss": {}}
	if out["boss_id"] != "":
		out["boss"] = boss_element(out["boss_id"])
	return out


## 섹터 추천 직업 (sortie_recommend.csv '추천 직업' 칸의 한글 직업 이름 → 직업 id)
static func recommend(sector: int) -> Dictionary:
	var classes: Array[String] = []
	for row: Dictionary in DataDB.get_table("sortie_recommend"):
		if int(String(row.get("섹터", "0")).get_slice(" ", 0)) != sector:
			continue
		for n: String in String(row.get("추천 직업", "")).split(",", false):
			var id: String = class_id_of(n.strip_edges())
			if id != "":
				classes.append(id)
	return {"classes": classes}


static func class_id_of(name_ko: String) -> String:
	for row: Dictionary in DataDB.get_table("class_base_stats"):
		if String(row.get("class_ko", "")) == name_ko:
			return String(row["class"])
	push_warning("[FloorInfo] 모르는 직업 이름: %s" % name_ko)
	return ""


## 명단 직업 중 추천 직업에 든 수
static func matched(info: Dictionary, roster_classes: Array) -> int:
	var n: int = 0
	for c: Variant in roster_classes:
		if info["recommend"].has(String(c)):
			n += 1
	return n


## 속성 이름 (번역 키 ELEM_*). "back|heavy"처럼 여러 개면 "/"로 이음
static func elem_text(e: String) -> String:
	if e == "" or e == "none":
		return TranslationServer.translate("ELEM_NONE")
	var parts: PackedStringArray = []
	for p: String in e.split("|", false):
		parts.append(TranslationServer.translate("ELEM_" + p.to_upper()))
	return "/".join(parts)


static func _ranked(count: Dictionary) -> Array:
	var out: Array = []
	for k: String in count:
		out.append([k, int(count[k])])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		return a[1] > b[1] if a[1] != b[1] else String(a[0]) < String(b[0]))
	return out


static func _cfg() -> Dictionary:
	return DataDB.get_tuning().get("floor_info", {})
