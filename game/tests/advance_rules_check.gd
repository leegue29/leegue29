extends Node
## 전직 규칙·저장 점검 (전직기획 v1 1장, 구현 2단계): 전직·재전직·합성 유지·망각의 성수·저장 검사·버전 변환

var _fails: int = 0


func _ok(cond: bool, msg: String) -> void:
	print("[AdvanceRulesCheck] %s %s" % ["OK  " if cond else "FAIL", msg])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")   # 업적 등이 진짜 계정 파일에 쓰이지 않게
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	_ok(Advance.material_count(Advance.OBLIVION_WATER) == 0 and p.has("materials"), "새 저장에 재료 칸, 성수 0")
	var fighter: Dictionary = Collection.char_by_uid(int(p["roster"][0]))
	_ok(Advance.branches(fighter).size() == 2, "파이터 갈래 2개")
	_ok(Advance.can_advance(fighter, "blademaster") == "ADVANCE_NEED_GRADE", "C등급은 전직 못 함")
	# 난이도별 조건 (2026-12-07 '25~35층 이후'): 쉬움 B·Lv15, 보통 B·Lv17, 어려움 A·Lv22
	_ok(Advance.required_grade(0) == "B" and Advance.required_level(0) == 16 and Advance.required_grade(1) == "B" 			and Advance.required_level(1) == 17 and Advance.required_grade(2) == "A" and Advance.required_level(2) == 22,
			"난이도별 전직 조건 B15·B17·A22")
	fighter["grade"] = "B"
	fighter["level"] = 16
	_ok(Advance.can_advance(fighter, "blademaster") == "ADVANCE_NEED_LEVEL", "보통 B등급 Lv16은 레벨 모자람")
	_ok(Advance.reason_text("ADVANCE_NEED_LEVEL").contains("17") and Advance.reason_text("ADVANCE_NEED_GRADE").contains("B"), "못 하는 이유 글에 조건 숫자")
	GameState.difficulty = GameState.Difficulty.HARD
	fighter["level"] = 30
	_ok(Advance.can_advance(fighter, "blademaster") == "ADVANCE_NEED_GRADE", "어려움은 B등급으로 못 함 (A부터)")
	GameState.difficulty = GameState.Difficulty.EASY
	fighter["level"] = 15
	_ok(Advance.can_advance(fighter, "blademaster") == "ADVANCE_NEED_LEVEL", "쉬움 B등급 Lv15는 레벨 모자람")
	fighter["level"] = 16
	p["gold"] = 5000
	_ok(Advance.can_advance(fighter, "blademaster") == "", "쉬움은 B등급 Lv16부터 됨")
	GameState.difficulty = GameState.Difficulty.NORMAL
	fighter["grade"] = "S"
	fighter["level"] = 17
	p["gold"] = 500
	_ok(Advance.can_advance(fighter, "blademaster") == "ADVANCE_NO_GOLD", "금화 모자람 (%d < %d)" % [500, Advance.gold_cost()])
	_ok(Advance.can_advance(fighter, "crusader") == "ADVANCE_WRONG_BRANCH", "다른 직업 갈래는 못 고름")
	p["gold"] = 5000
	_ok(Advance.advance(fighter, "blademaster") == "" and Advance.of(fighter) == "blademaster", "블레이드마스터로 전직")
	_ok(int(p["gold"]) == 5000 - Advance.gold_cost() and Advance.gold_cost() == 1000, "전직 금화 1000 냄")
	_ok(Advance.can_advance(fighter, "warlord") == "ADVANCE_ALREADY", "두 번 전직 못 함")
	var sub: Dictionary = Collection.char_by_uid(int(p["roster"][1]))
	sub["grade"] = "S"
	_ok(Advance.can_advance(sub, "blademaster") == "ADVANCE_SUB" and Advance.branches(sub).is_empty(), "하위 캐릭터는 전직 없음")
	# 재전직
	fighter["level"] = 30
	fighter["exp"] = 123
	p["gold"] = 25000
	_ok(Advance.can_readvance(fighter, "warlord") == "READVANCE_NO_ITEM", "성수 없으면 재전직 못 함")
	_ok(Advance.on_dragon_first_clear() == 1 and Advance.material_count(Advance.OBLIVION_WATER) == 1, "드래곤 첫 처치 성수 +1")
	_ok(Advance.can_readvance(fighter, "blademaster") == "READVANCE_SAME", "같은 갈래로는 재전직 없음")
	p["gold"] = 19999
	_ok(Advance.can_readvance(fighter, "warlord") == "ADVANCE_NO_GOLD", "재전직 금화 20000 필요")
	p["gold"] = 25000
	_ok(Advance.readvance(fighter, "warlord") == "" and Advance.of(fighter) == "warlord", "워로드로 재전직")
	_ok(int(fighter["level"]) == 1 and int(fighter["exp"]) == 0 and fighter["grade"] == "S", "레벨 1·경험치 0, 등급 그대로")
	_ok(int(p["gold"]) == 5000 and Advance.material_count(Advance.OBLIVION_WATER) == 0, "성수 1·금화 20000 냄")
	# 합성: 재료 갈래가 넘어옴 / 둘 다 전직이면 대상 갈래
	p["gold"] = 100000
	var t: Dictionary = Collection.add_char("fighter", "S")
	var m: Dictionary = Collection.add_char("fighter", "S")
	m["advance"] = "blademaster"
	_ok(Fusion.is_precious(t, m, true), "전직한 재료는 아까운 재료")
	_ok(Fusion.apply(t, m, true)["ok"] and Advance.of(t) == "blademaster", "전직 안 한 대상 + 전직 재료 → 재료 갈래")
	var m2: Dictionary = Collection.add_char("fighter", "S")
	m2["advance"] = "warlord"
	_ok(Fusion.apply(t, m2, true)["ok"] and Advance.of(t) == "blademaster", "둘 다 전직 → 대상 갈래")
	var t2: Dictionary = Collection.add_char("paladin", "S")
	var m3: Dictionary = Collection.add_char("fighter", "S")
	m3["advance"] = "warlord"
	var r3: Dictionary = Fusion.apply(t2, m3, true)
	_ok(not r3["ok"] or Advance.of(t2) == "", "다른 직업 재료의 갈래는 안 넘어옴")
	# 저장 검사
	var data: Dictionary = p.duplicate(true)
	data.erase("materials")
	data["chars"].append({"uid": 9001, "id": "fighter", "grade": "S", "stars": 0, "level": 1, "exp": 0, "fusion": 0.0, "advance": "ranger"})
	data["chars"].append({"uid": 9002, "id": "elf", "grade": "C", "stars": 0, "level": 1, "exp": 0, "fusion": 0.0, "advance": "ranger"})
	data["chars"].append({"uid": 9003, "id": "elf", "grade": "SS", "stars": 0, "level": 1, "exp": 0, "fusion": 0.0, "advance": "wind_dancer"})
	var fixes: int = GameState.sanitize(data)
	var by_uid: Dictionary = {}
	for c: Dictionary in data["chars"]:
		by_uid[int(c["uid"])] = c
	_ok(fixes >= 3 and data.has("materials"), "저장 검사: 재료 칸 채움 (고침 %d)" % fixes)
	_ok(Advance.of(by_uid[9001]) == "" and Advance.of(by_uid[9002]) == "" and Advance.of(by_uid[9003]) == "wind_dancer", "다른 직업 갈래·조건 등급 미만 전직은 지우고 맞는 것은 남김")
	data["materials"] = {"oblivion_water": -3}
	GameState.sanitize(data)
	_ok(int(data["materials"]["oblivion_water"]) == 0, "음수 재료는 0")
	# 저장 버전 1 → 2
	var old: Dictionary = {"version": 1, "chars": [], "items": []}
	SaveManager.migrate(old)
	_ok(int(old["version"]) == SaveManager.SAVE_VERSION and SaveManager.SAVE_VERSION == 2 and old.has("materials"), "예전 저장(버전 1)에 재료 칸")
	# 번역 키
	for key: String in ["ITEM_OBLIVION_WATER", "MATERIAL_GOT", "ADVANCE_SUB", "ADVANCE_ALREADY", "ADVANCE_WRONG_BRANCH",
			"ADVANCE_NEED_GRADE", "ADVANCE_NEED_LEVEL", "ADVANCE_NO_GOLD", "READVANCE_NOT_YET", "READVANCE_SAME", "READVANCE_NO_ITEM"]:
		_ok(tr(key) != key, "번역 키 %s" % key)
	print("[AdvanceRulesCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
