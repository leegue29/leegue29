extends Node
## 1~40층(섹터 1·2) 설계도 점검 (기획서 4-1, 5-2, 7-1).
## 실행 (game 폴더에서):
##   godot --headless --path . res://tests/floor_plan_check.tscn
## 확인: 층 유형이 20층 패턴과 맞는지, 신규 몬이 그 층에 나오는지, 웨이브 4~7마리, 보스 층에 보스,
##       엘리트 전초 층에 정예 개체, 같은 층은 언제나 같은 결과.

const EXPECTED: Dictionary = {
	1: "intro", 3: "event", 13: "event", 5: "elite_boss", 15: "elite_boss", 9: "elite_outpost", 18: "elite_outpost",
	10: "midboss", 19: "dragon_sub", 20: "dragon",
}

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	if not cond:
		_fails += 1
		print("[PlanCheck] FAIL " + text)


func _ready() -> void:
	var max_floor: int = int(DataDB.get_tuning()["floors"]["max_floor"])
	for f: int in range(1, max_floor + 1):
		var plan: Dictionary = FloorPlan.build(f)
		var again: Dictionary = FloorPlan.build(f)
		_ok(JSON.stringify(plan) == JSON.stringify(again), "%d층: 다시 만들면 결과가 다름" % f)
		var want: String = EXPECTED.get((f - 1) % 20 + 1, "normal")
		_ok(plan["type"] == want, "%d층: 유형 %s (기대 %s)" % [f, plan["type"], want])
		var seen: Dictionary = {}
		var elites: int = 0
		var total: int = 0
		var wave_texts: Array[String] = []
		for z: Dictionary in plan["zones"]:
			for w: Array in z["waves"]:
				var normal_count: int = 0
				var ids: Array[String] = []
				for e: Dictionary in w:
					seen[e["id"]] = true
					total += 1
					if e.get("elite", false):
						elites += 1
					if not e.get("training", false):
						normal_count += 1
					ids.append(("*" if e.get("elite", false) else "") + String(e["id"]))
				_ok(normal_count >= (3 if plan["type"] == "intro" else 4) and normal_count <= 7, "%d층: 웨이브 %d마리" % [f, normal_count])
				wave_texts.append("[" + " ".join(ids) + "]")
			if z["boss"]:
				wave_texts.append("[보스 %s]" % plan["boss_id"])
		for id: String in plan["new_monsters"]:
			if plan["type"] in ["dragon_sub", "dragon"]:
				continue
			_ok(seen.has(id), "%d층: 신규 몬 #%s가 안 나옴" % [f, id])
		if plan["type"] in ["elite_boss", "midboss", "dragon_sub", "dragon"]:
			_ok(plan["boss_id"] != "", "%d층: 보스 없음" % f)
		if plan["type"] == "elite_outpost":
			_ok(elites > 0, "%d층: 정예 개체 없음" % f)
		for id: String in plan["pool"] + Array(plan["guests"]):
			_ok(DataDB.get_tuning()["monsters"].has(id), "%d층: 몬스터 #%s 설정 없음" % [f, id])
		if plan["boss_id"] != "":
			_ok(ResourceLoader.exists(DataDB.get_tuning()["bosses"][plan["boss_id"]]["texture"]), "%d층: 보스 그림 없음" % f)
			_ok(BossRig.has_rig(String(DataDB.get_tuning()["bosses"][plan["boss_id"]]["texture"]).trim_prefix("res://assets/").trim_suffix(".png")), "%d층: 보스 부위 움직임(config/boss_rigs.json) 없음" % f)
		_ok(tr("SCENE_F%d" % f) != "SCENE_F%d" % f, "%d층: 장면 이름 번역 없음" % f)
		if plan["boss_id"] != "":
			var bkey: String = "BOSS_" + String(plan["boss_id"]).to_upper()
			_ok(tr(bkey) != bkey, "%d층: 보스 이름 번역 없음" % f)
		print("[PlanCheck] %2d층 %-13s %s %s" % [f, plan["type"], plan["background"], " ".join(wave_texts)])
	print("[PlanCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
