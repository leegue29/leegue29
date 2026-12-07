extends Node
## 전직 데이터 점검 (전직기획 v1): class_advance·advance_skills·advance_rules 표와 침식·쇠약 상태이상

var _fails: int = 0


func _ok(cond: bool, msg: String) -> void:
	print("[AdvanceDataCheck] %s %s" % ["OK  " if cond else "FAIL", msg])
	if not cond:
		_fails += 1


func _ready() -> void:
	var advances: Array[Dictionary] = DataDB.get_table("class_advance")
	_ok(advances.size() == 12, "전직 갈래 12개 (%d)" % advances.size())
	var base_classes: Array = []
	for row: Dictionary in DataDB.get_table("class_base_stats"):
		base_classes.append(row["class"])
	for class_id: String in base_classes:
		var two: Array[Dictionary] = DataDB.get_advances_for_class(class_id)
		_ok(two.size() == 2 and two[0]["branch"] == "A" and two[1]["branch"] == "B", "%s 갈래 A·B" % class_id)
	var stat_ids: Array = ["str", "dex", "int", "wis", "con"]
	for row: Dictionary in advances:
		var mains: PackedStringArray = str(row["main_stats"]).split("|")
		_ok(mains.size() == 2 and stat_ids.has(mains[0]) and stat_ids.has(mains[1]), "%s 주 능력치 2개 (%s)" % [row["id"], row["main_stats"]])
		_ok(["melee", "mid", "ranged"].has(row["band"]), "%s 거리 띠 %s" % [row["id"], row["band"]])
		_ok(str(row["bonus_1"]) != "" and str(row["bonus_1_value"]).is_valid_float(), "%s 보정 1" % row["id"])
		var skills: Array[Dictionary] = DataDB.get_advance_skills(row["id"])
		var slots: Array = skills.map(func(s: Dictionary) -> String: return s["slot"])
		_ok(slots.has("ultimate") and slots.has("passive_adv") and skills.size() >= 4, "%s 스킬 %d개 (필살기·패시브 포함)" % [row["id"], skills.size()])
		for s: Dictionary in skills:
			var base_ok: bool = s["slot"] == "passive_adv" or s["base_skill"] == "basic" \
				or not DataDB.get_row("skills", "id", s["base_skill"]).is_empty()
			_ok(base_ok and not str(s["id"]).contains(" "), "%s/%s → %s" % [row["id"], s["base_skill"], s["id"]])
	_ok(DataDB.get_advance_rule("advance_gold") == "1000", "전직 금화 1000")
	_ok(DataDB.get_advance_rule("readvance_gold") == "20000", "재전직 금화 20000")
	_ok(DataDB.get_advance_rule("readvance_item") == "oblivion_water", "재전직 아이템 망각의 성수")
	_ok(is_equal_approx(float(DataDB.get_advance_rule("stat_mult")) * float(DataDB.get_advance_rule("main_stat_mult")), 1.2075), "주 능력치 합 ×1.2075")
	var statuses: Array = DataDB.get_table("status_effects").map(func(r: Dictionary) -> String: return r["status"])
	_ok(statuses.has("erosion") and statuses.has("wither"), "상태이상 침식·쇠약")
	print("[AdvanceDataCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
