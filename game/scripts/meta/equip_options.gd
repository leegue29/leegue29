class_name EquipOptions
extends RefCounted
## 장비 추가 옵션 (기획서 2-1 '장비 추가 옵션': 일반 0 · 고급 1 · 희귀 2 · 영웅 3 · 전설 3 + 고유 효과 · 신화 4 + 고유 효과).
## 개수는 data/grades.csv equip_options, 옵션 종류·수치는 tuning equip_options (기획서에 없어 임시값).
## 장비마다 it.opts = [{id, value}] (value는 % 정수), 전설 이상이면 it.unique = 부위 고유 효과 id.
## 장비가 생길 때(add_item)와 등급이 오를 때(합성) 모자란 만큼 뽑아 채움 — 이미 붙은 옵션은 그대로.


static func cfg() -> Dictionary:
	return DataDB.get_tuning()["equip_options"]


## 이 등급의 옵션 개수 ("3 + 고유 효과" → 3)
static func count_for(grade: String) -> int:
	return int(DataDB.parse_amount(String(DataDB.get_row("grades", "char_grade", grade).get("equip_options", "0")), 0))


## 이 등급에 고유 효과가 붙는지 ("고유" 글자가 있으면)
static func has_unique(grade: String) -> bool:
	return String(DataDB.get_row("grades", "char_grade", grade).get("equip_options", "")).contains("고유")


## 옵션 채우기. 돌려줌: 새로 붙은 옵션 수
static func fill(it: Dictionary) -> int:
	var slot: String = Collection.item_slot(String(it["kind"]))
	var pool: Dictionary = cfg()["pools"][slot]
	if not it.has("opts"):
		it["opts"] = []
	var opts: Array = it["opts"]
	var have: Array = []
	for o: Dictionary in opts:
		have.append(String(o["id"]))
	var added: int = 0
	while opts.size() < count_for(String(it["grade"])):
		var left: Array = []
		for id: String in pool:
			if not id in have:
				left.append(id)
		if left.is_empty():
			break
		var id: String = left.pick_random()
		var r: Array = pool[id]
		opts.append({"id": id, "value": randi_range(int(r[0]), int(r[1]))})
		have.append(id)
		added += 1
	if has_unique(String(it["grade"])) and String(it.get("unique", "")) == "":
		it["unique"] = String(cfg()["unique"][slot]["id"])
	return added


## 출진 정보(member_build)의 장비 옵션 합계: {sum: {id: %}, unique: [id, ...]}
static func totals(build: Dictionary) -> Dictionary:
	var sum: Dictionary = {}
	var uniques: Array = []
	for slot: String in Collection.SLOTS:
		if not build.has(slot):
			continue
		for o: Dictionary in build[slot].get("opts", []):
			sum[o["id"]] = int(sum.get(o["id"], 0)) + int(o["value"])
		var u: String = String(build[slot].get("unique", ""))
		if u != "":
			uniques.append(u)
	return {"sum": sum, "unique": uniques}


## 고유 효과 설정 (id로 찾기)
static func unique_cfg(id: String) -> Dictionary:
	for slot: String in cfg()["unique"]:
		if String(cfg()["unique"][slot]["id"]) == id:
			return cfg()["unique"][slot]
	return {}


## 화면 글: "공격력 +6%"
static func describe(o: Dictionary) -> String:
	return TranslationServer.translate("OPT_" + String(o["id"]).to_upper()) % int(o["value"])


static func describe_unique(id: String) -> String:
	var u: Dictionary = unique_cfg(id)
	var text: String = TranslationServer.translate("OPT_UNIQUE_" + id.to_upper())
	return text % int(u["value"]) if u.has("value") else text


## 장비 한 개의 옵션 글 한 줄 ("공격력 +6% · 치명타 +3% · 고유: …")
static func line(it: Dictionary) -> String:
	var parts: Array[String] = []
	for o: Dictionary in it.get("opts", []):
		parts.append(describe(o))
	if String(it.get("unique", "")) != "":
		parts.append(describe_unique(String(it["unique"])))
	return " · ".join(parts)
