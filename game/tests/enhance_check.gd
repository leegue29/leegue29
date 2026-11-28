extends Node
## 장비 강화 점검 (기획서 2-1·2-4): 강화 상한(data/grades.csv), 필요 경험치(tuning progression.enhance_need),
## 장비 경험치팩, 능력치 +4%/단계, 합성으로 등급이 올라도 강화 유지, 불러오기 검사, 아까운 재료·팩 낭비 막기.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/enhance_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves/).

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[EnhanceCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	_caps()
	_exp_and_packs()
	_stats()
	_fusion_keeps()
	_waste_guards()
	_sanitize()
	GameState.profile = {}
	print("[EnhanceCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _prog() -> Dictionary:
	return DataDB.get_tuning()["progression"]


func _caps() -> void:
	var want: Dictionary = {"C": 3, "B": 5, "A": 7, "S": 8, "SS": 9, "SSS": 10}
	for g: String in want:
		_ok(Grades.enhance_cap(g) == int(want[g]), "%s 강화 상한 +%d" % [g, Grades.enhance_cap(g)])


func _exp_and_packs() -> void:
	var base: int = int(_prog()["enhance_need"])
	var it: Dictionary = Collection.add_item("longsword", "C")
	_ok(Collection.enhance_need(it) == base, "+0→+1 필요 %d" % Collection.enhance_need(it))
	it["enh"] = 2
	_ok(Collection.enhance_need(it) == base * 3, "+2→+3 필요 %d (= 기본 × 3)" % Collection.enhance_need(it))
	it["enh"] = 0
	# 한 번에 여러 단계
	var up: int = Collection.add_item_exp(it, base + base * 2)
	_ok(up == 2 and int(it["enh"]) == 2 and int(it["enh_exp"]) == 0, "경험치 %d → 한 번에 +2 (%d단계, 남은 %d)" % [base * 3, up, int(it["enh_exp"])])
	# 상한에서 멈추고 남은 경험치는 버림
	up = Collection.add_item_exp(it, 99999)
	_ok(up == 1 and int(it["enh"]) == 3 and int(it["enh_exp"]) == 0, "C는 +3에서 멈춤, 남은 경험치 0")
	# 장비 경험치팩 소: C 장비 +0→+3에 몇 개
	var s: int = int(_prog()["equip_packs"]["S"])
	var total: int = base * (1 + 2 + 3)
	var it2: Dictionary = Collection.add_item("longsword", "C")
	GameState.profile["packs"]["equip_S"] = 20
	var used: int = 0
	while int(it2["enh"]) < 3 and used < 20:
		Fusion.use_pack(it2, false, "equip_S")
		used += 1
	_ok(used == ceili(float(total) / s), "C +0→+3: 장비 경험치팩 소 %d개 (경험치 %d)" % [used, total])
	_ok(int(GameState.profile["packs"]["equip_S"]) == 20 - used, "쓴 만큼 팩이 줄어듦")
	_ok(Fusion.use_pack(it2, true, "equip_S") == -1, "장비 팩을 캐릭터용으로 쓰면 거부")
	_ok(Fusion.use_pack(it2, false, "char_S") == -1, "캐릭터 팩을 장비에 쓰면 거부")
	GameState.profile["packs"]["equip_M"] = 0
	_ok(Fusion.use_pack(it2, false, "equip_M") == -1, "팩이 없으면 거부")
	_char_packs()


## 캐릭터 경험치팩 = max(기획서 값, 가장 높은 층 첫 클리어 경험치 × 배율)
func _char_packs() -> void:
	var prog: Dictionary = _prog()
	var p: Dictionary = GameState.profile
	var keep: int = int(p.get("highest", 0))
	p["highest"] = 0
	_ok(Fusion.pack_exp("char_S") == int(prog["char_packs"]["S"]), "아직 깬 층이 없으면 캐릭터 팩 소 = 기획서 값 %d" % Fusion.pack_exp("char_S"))
	p["highest"] = 20
	var fe: float = float(prog["floor_exp"]) * 20.0
	for size: String in ["S", "M", "L"]:
		var want: int = maxi(int(prog["char_packs"][size]), roundi(fe * float(prog["char_pack_floor_mult"][size])))
		_ok(Fusion.pack_exp("char_" + size) == want, "20층까지 깼으면 캐릭터 팩 %s = %d" % [size, Fusion.pack_exp("char_" + size)])
	_ok(Fusion.pack_exp("equip_S") == int(prog["equip_packs"]["S"]), "장비 팩은 층과 상관없음 (%d)" % Fusion.pack_exp("equip_S"))
	GameState.difficulty = GameState.Difficulty.HARD
	_ok(Fusion.pack_exp("char_S") == roundi(fe * GameState.exp_mult(20) * float(prog["char_pack_floor_mult"]["S"])),
			"어려움은 층 경험치 배율도 따름 (20층 소 %d)" % Fusion.pack_exp("char_S"))
	GameState.difficulty = GameState.Difficulty.NORMAL
	var c: Dictionary = Collection.add_char("fighter", "C")
	c["level"] = 10
	p["packs"]["char_S"] = 1
	var up: int = Fusion.use_pack(c, true, "char_S")
	_ok(up >= 0 and int(c["level"]) == 10 + up, "20층 캐릭터 팩 소 1개로 Lv10 → Lv%d (Lv10→11 필요 %d)" % [int(c["level"]), Collection.level_need(10)])
	p["highest"] = keep


func _stats() -> void:
	var base: float = float(DataDB.get_tuning()["weapons"]["longsword"]["attack"])
	_ok(is_equal_approx(Collection.item_value(base, "C", 3), base * 1.12), "롱소드 C +3 = 기본 × 1.12 (%.1f)" % Collection.item_value(base, "C", 3))
	var row: Dictionary = DataDB.get_row("class_base_stats", "class", "fighter")
	var b0: Dictionary = {"level": 10, "grade": "C", "weapon": {"kind": "longsword", "grade": "C", "enh": 0},
			"armor": {"kind": DataDB.get_tuning()["class_armor"]["fighter"], "grade": "C", "enh": 0}}
	var b3: Dictionary = b0.duplicate(true)
	b3["weapon"]["enh"] = 3
	b3["armor"]["enh"] = 3
	var s0: Dictionary = Combat.member_stats(row, b0)
	var s3: Dictionary = Combat.member_stats(row, b3)
	_ok(float(s3["phys_attack"]) > float(s0["phys_attack"]) and float(s3["defense"]) > float(s0["defense"]),
			"파이터 Lv10 C: +3이면 물리 %.0f→%.0f (%+.1f%%), 방어 %.0f→%.0f" % [float(s0["phys_attack"]), float(s3["phys_attack"]),
			(float(s3["phys_attack"]) / float(s0["phys_attack"]) - 1.0) * 100.0, float(s0["defense"]), float(s3["defense"])])
	# 합성으로 등급 하나 올리는 것과 비교
	var bb: Dictionary = b0.duplicate(true)
	bb["weapon"]["grade"] = "B"
	var sb: Dictionary = Combat.member_stats(row, bb)
	print("[EnhanceCheck] 참고: 무기 C+3 물리 %.0f · 무기 B+0 물리 %.0f" % [float(s3["phys_attack"]), float(sb["phys_attack"])])


func _fusion_keeps() -> void:
	GameState.profile["gold"] = 999999
	var t: Dictionary = Collection.add_item("longsword", "C")
	Collection.add_item_exp(t, 99999)
	_ok(int(t["enh"]) == 3, "합성 전 C +3")
	var r: Dictionary = {}
	for i: int in 5:
		r = Fusion.apply(t, Collection.add_item("longsword", "C"), false)
		if r["grade_up"]:
			break
	_ok(t["grade"] == "B" and int(t["enh"]) == 3, "합성으로 B가 돼도 +3 유지 (지금 %s +%d)" % [t["grade"], int(t["enh"])])
	GameState.profile["packs"]["equip_S"] = 10
	_ok(Fusion.use_pack(t, false, "equip_S") >= 0 and int(t["enh_exp"]) > 0, "B가 되면 상한 +5라 다시 강화 가능")


func _waste_guards() -> void:
	var t: Dictionary = Collection.add_item("longsword", "C")
	var mat: Dictionary = Collection.add_item("longsword", "C")
	_ok(not Fusion.is_precious(t, mat, false), "+0 같은 장비는 아깝지 않은 재료")
	mat["enh"] = 2
	_ok(Fusion.is_precious(t, mat, false), "강화한 장비(+2)는 아까운 재료 (두 번 눌러야 씀)")
	var plan: Dictionary = Fusion.auto_plan(t, false)
	_ok(not (plan["uids"] as Array).has(int(mat["uid"])), "자동 합성은 강화한 장비를 재료로 안 씀")
	# 상한에서 팩을 누르면 팩이 사라지지 않아야 함
	var capped: Dictionary = Collection.add_item("longsword", "C")
	Collection.add_item_exp(capped, 99999)
	GameState.profile["packs"]["equip_S"] = 3
	var res: int = Fusion.use_pack(capped, false, "equip_S")
	_ok(res == -1 and int(GameState.profile["packs"]["equip_S"]) == 3, "강화 상한이면 팩을 안 씀 (결과 %d, 남은 팩 %d)" % [res, int(GameState.profile["packs"]["equip_S"])])
	_ok(not Fusion.can_use_pack(capped, false), "강화 상한이면 팩 버튼이 꺼짐")
	var c: Dictionary = Collection.add_char("fighter", "C")
	c["level"] = Grades.level_cap("C")
	GameState.profile["packs"]["char_S"] = 3
	_ok(Fusion.use_pack(c, true, "char_S") == -1 and int(GameState.profile["packs"]["char_S"]) == 3, "레벨 상한 캐릭터도 팩을 안 씀")
	_ok(not Fusion.can_use_pack(c, true), "레벨 상한이면 캐릭터 팩 버튼도 꺼짐")


func _sanitize() -> void:
	var data: Dictionary = GameState.profile.duplicate(true)
	data["items"] = [
		{"uid": 9001, "kind": "longsword", "grade": "C", "enh": 99, "enh_exp": 5, "fusion": 0.0, "owner": 0},
		{"uid": 9002, "kind": "longsword", "grade": "B", "enh": 2, "fusion": 0.0, "owner": 0},
		{"uid": 9003, "kind": "longsword", "grade": "B", "enh": -4, "enh_exp": -50, "fusion": 0.0, "owner": 0}]
	data["uid_next"] = 9100
	GameState.sanitize(data)
	var by: Dictionary = {}
	for e: Dictionary in data["items"]:
		by[int(e["uid"])] = e
	_ok(int(by[9001]["enh"]) == 3, "불러오기: C +99 → +3")
	_ok(by[9002].has("enh_exp") and int(by[9002]["enh_exp"]) == 0, "불러오기: 강화 경험치가 없으면 0으로 채움")
	_ok(int(by[9003]["enh"]) == 0 and int(by[9003]["enh_exp"]) == 0, "불러오기: 음수 강화·경험치 → 0")
	# 채운 뒤 팩을 써도 멈추지 않음
	GameState.profile["items"].append(by[9002])
	GameState.profile["packs"]["equip_S"] = 1
	_ok(Fusion.use_pack(by[9002], false, "equip_S") == 0 and int(by[9002]["enh_exp"]) == 100, "고친 장비에 팩 사용 가능")
