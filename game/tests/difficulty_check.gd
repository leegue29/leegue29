extends Node
## 난이도 3단계 점검 (기획서 8장): 난이도별 전투 배율·예고·광폭화·금화·카드 등급, 드래곤 도전 조건 읽기·판정·패널티,
## 어려움 시작 보너스와 해금.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/difficulty_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves/).

const D := GameState.Difficulty

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[DifficultyCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_numbers()
	_cards()
	_requirements()
	_profiles()
	_shop_guarantee()
	_demo()
	_stage_checks.call_deferred()


func _use(d: int) -> void:
	GameState.difficulty = d as GameState.Difficulty


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001


func _numbers() -> void:
	var want: Dictionary = {
		D.EASY: [0.7, 0.6, 0.8, 0.3, 0.0], D.NORMAL: [1.0, 1.0, 1.0, 0.0, 480.0], D.HARD: [1.8, 1.5, 1.5, -0.2, 360.0]}
	for d: int in want:
		_use(d)
		var w: Array = want[d]
		var got: Array = [Combat.difficulty_mult("monster_hp"), Combat.difficulty_mult("monster_attack"), Combat.difficulty_mult("gold_reward"),
				DifficultyRules.telegraph_offset(), DifficultyRules.dragon_enrage_seconds()]
		var same: bool = true
		for i: int in w.size():
			same = same and _near(float(got[i]), float(w[i]))
		_ok(same, "%s: HP ×%.1f 공격 ×%.1f 금화 ×%.1f 예고 %+.1f초 광폭화 %.0f초" % [DifficultyRules.key(), got[0], got[1], got[2], got[3], got[4]])
	var pen: Array = []
	for d: int in [D.EASY, D.NORMAL, D.HARD]:
		_use(d)
		pen.append(DifficultyRules.under_requirement())
	_ok(not pen[0]["shield"] and pen[1]["shield"] and pen[2]["shield"]
			and _near(pen[0]["damage_taken"], 0.25) and _near(pen[1]["damage_taken"], 0.5) and _near(pen[2]["damage_taken"], 0.5),
			"조건 미달: 쉬움 +25%(보호막 없음), 보통 보호막 +50%, 어려움 보호막 +50%")


func _cards() -> void:
	_use(D.NORMAL)
	var n1: Dictionary = CardRewards._caps(1)
	var n4: Dictionary = CardRewards._caps(61)
	_use(D.HARD)
	var h1: Dictionary = CardRewards._caps(1)
	var h6: Dictionary = CardRewards._caps(101)
	_use(D.EASY)
	var e4: Dictionary = CardRewards._caps(61)
	_ok(n1["sector_grade"] == "C" and n1["card_max"] == "B" and n1["dragon_max"] == "A" and n4["sector_grade"] == "B",
			"보통 섹터 카드 등급: 섹터1 C(최고 B, 드래곤 A), 섹터4 B")
	_ok(h1["sector_grade"] == "B" and h1["card_max"] == "A" and h1["dragon_max"] == "S" and h6["sector_grade"] == "S",
			"어려움: 섹터1 B(최고 A, 드래곤 S), 섹터6 S")
	_ok(e4["sector_grade"] == "C" and e4["card_max"] == "B", "쉬움: 섹터4 C(최고 B)")
	var gold: Array = []
	for d: int in [D.EASY, D.NORMAL, D.HARD]:
		_use(d)
		gold.append(int(CardRewards._make("gold", 12, "C")["amount"]))
	_ok(gold[0] < gold[1] and gold[2] > gold[1] and absi(gold[2] - roundi(gold[1] * 1.5)) <= 1,
			"금화 카드 (12층): 쉬움 %d / 보통 %d / 어려움 %d" % gold)


func _requirements() -> void:
	_use(D.NORMAL)
	var slots: Array = DifficultyRules.parse_requirement(DifficultyRules.requirement_text(40))
	_ok(slots.size() == 2 and slots[0]["classes"] == ["mage", "dwarf"] and slots[0]["grade"] == "B"
			and slots[1]["classes"].is_empty() and slots[1]["grade"] == "B" and int(slots[1]["count"]) == 2,
			"40층 보통 '%s' 읽기" % DifficultyRules.requirement_text(40))
	var s20: Array = DifficultyRules.parse_requirement(DifficultyRules.requirement_text(20))
	_ok(s20.size() == 2 and s20[1]["grade"] == "" and int(s20[1]["count"]) == 1, "20층 '+ 1명' = 등급 상관없이 아무나 1명")
	var s100: Array = DifficultyRules.parse_requirement(DifficultyRules.requirement_text(100))
	_ok(s100.size() == 3 and s100[0]["classes"] == ["paladin"] and s100[1]["classes"] == ["fighter"] and s100[1]["grade"] == "SS"
			and int(s100[2]["count"]) == 3, "100층 '%s' 읽기" % DifficultyRules.requirement_text(100))
	_use(D.HARD)
	var h40: Array = DifficultyRules.parse_requirement(DifficultyRules.requirement_text(40))
	_ok(h40[0]["grade"] == "A" and h40[1]["grade"] == "A", "40층 어려움 '%s' (표 S → A)" % DifficultyRules.requirement_text(40))
	var s120: Array = DifficultyRules.parse_requirement(DifficultyRules.requirement_text(120))
	_ok(s120.size() == 3 and s120[0]["grade"] == "★2" and DifficultyRules.grade_step("★2") > DifficultyRules.grade_step("SSS"),
			"120층 어려움 '%s' (각성 ★) 읽기" % DifficultyRules.requirement_text(120))
	var s60: Array = DifficultyRules.parse_requirement(DifficultyRules.requirement_text(60))
	_ok(s60[0]["classes"] == ["mage", "elf"] and s60[0]["grade"] == "SS", "60층 어려움 냉기 직업 SS")
	# 판정
	_use(D.NORMAL)
	var good: Array = [{"class": "dwarf", "grade": "A"}, {"class": "fighter", "grade": "A"}, {"class": "elf", "grade": "S"}]
	var no_fire: Array = [{"class": "fighter", "grade": "A"}, {"class": "paladin", "grade": "A"}, {"class": "elf", "grade": "S"}]
	var low: Array = [{"class": "mage", "grade": "B"}, {"class": "fighter", "grade": "C"}, {"class": "elf", "grade": "B"}]
	var with_sub: Array = [{"class": "mage", "grade": "A"}, {"class": "fighter", "grade": "A"}, {"class": "elf", "grade": "A", "sub": true}]
	var p_good: Dictionary = DifficultyRules.penalty(40, good)
	var p_fire: Dictionary = DifficultyRules.penalty(40, no_fire)
	var p_low: Dictionary = DifficultyRules.penalty(40, low)
	var p_sub: Dictionary = DifficultyRules.penalty(40, with_sub)
	_ok(p_good["check"]["all_ok"] and not p_good["shield"] and p_good["damage_taken"] == 0.0, "40층 드워프A+A+S → 충족, 패널티 없음")
	_ok(not p_fire["check"]["class_ok"] and p_fire["shield"] and _near(p_fire["damage_taken"], 0.5), "화염 직업 없음 → 보호막 + 받는 피해 +50%")
	_ok(p_low["check"]["class_ok"] and not p_low["shield"] and _near(p_low["damage_taken"], 0.5), "등급만 모자람 → 보호막 없이 받는 피해 +50%")
	_ok(not p_sub["check"]["all_ok"], "하위 캐릭터는 조건에 세지 않음")
	_use(D.EASY)
	var p_easy: Dictionary = DifficultyRules.penalty(40, no_fire)
	_ok(not p_easy["shield"] and _near(p_easy["damage_taken"], 0.25), "쉬움 조건 미달 → 보호막 없음, 받는 피해 +25%")
	_use(D.HARD)
	var p_hard: Dictionary = DifficultyRules.penalty(40, no_fire)
	_ok(p_hard["shield"] and _near(p_hard["damage_taken"], 0.5), "어려움 조건 미달 → 보호막 + 받는 피해 +50%% (%.2f)" % p_hard["damage_taken"])
	_ok(not DifficultyRules.check(19, good)["has_req"], "드래곤 층이 아니면 조건 없음")
	_use(D.NORMAL)
	var lbl: String = DifficultyRules.slot_label(slots[1])
	_ok(lbl.contains("×2"), "조건 칸 표시: '%s' / '%s'" % [DifficultyRules.slot_label(slots[0]), lbl])


func _profiles() -> void:
	SaveManager.account = {}
	SaveManager.device = {}
	GameState.new_profile(D.HARD, "fighter")
	var main: Dictionary = Collection.char_by_uid(int(GameState.profile["roster"][0]))
	var start_gold: int = int(DataDB.get_tuning()["start"]["gold"])
	_ok(main["grade"] == "B" and int(GameState.profile["gold"]) == start_gold + 5000, "어려움 시작: 직업 캐릭터 %s, 금화 %d" % [main["grade"], int(GameState.profile["gold"])])
	# 어려움은 상점이 처음부터 열림 (2026-12-02), 10층에서는 진열만 새로 바뀌고 20층에서 2단계
	var hard_stock: Array = Shop.stock().duplicate(true)
	_ok(Shop.tier() == 1 and hard_stock.size() == 6, "어려움 시작: 상점 %d단계, 진열 %d칸" % [Shop.tier(), hard_stock.size()])
	GameState.on_floor_cleared(10, [])
	var t10: int = Shop.tier()
	GameState.on_floor_cleared(20, [])
	_ok(t10 == 1 and Shop.tier() == 2, "어려움 상점 단계: 10층 뒤 %d, 20층 뒤 %d" % [t10, Shop.tier()])
	GameState.new_profile(D.NORMAL, "fighter")
	main = Collection.char_by_uid(int(GameState.profile["roster"][0]))
	_ok(main["grade"] == "C" and int(GameState.profile["gold"]) == start_gold, "보통 시작: 직업 캐릭터 C, 금화 %d" % start_gold)
	_ok(not Shop.is_open(), "보통 시작: 상점 닫힘")
	var last: int = DifficultyRules.hard_unlock_floor()
	_ok(last == int(DataDB.get_tuning()["floors"]["max_floor"]), "어려움 해금 층 = %d층 (지금 버전의 마지막 층)" % last)
	GameState.on_floor_cleared(last - 1, [])
	_ok(not DifficultyRules.is_hard_unlocked(), "보통 %d층까지는 어려움 잠김" % (last - 1))
	var r: Dictionary = GameState.on_floor_cleared(last, [])
	_ok(DifficultyRules.is_hard_unlocked() and r["hard_unlocked"], "보통 %d층 클리어 → 어려움 열림" % last)
	SaveManager.account = {}
	SaveManager.device = {}
	GameState.new_profile(D.EASY, "fighter")
	GameState.on_floor_cleared(last, [])
	_ok(not DifficultyRules.is_hard_unlocked(), "쉬움으로 깨면 어려움이 열리지 않음")
	SaveManager.account = {}
	SaveManager.device = {}


func _make_stage(floor_num: int, grade: String) -> FloorStage:
	GameState.profile = {}
	GameState.current_floor = floor_num
	var st: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	st.floor_override = floor_num
	st.auto_waves = false
	st.fallback_grade_override = grade
	add_child(st)
	return st


## 실제 층에서: 보스 HP·예고·광폭화 배율, 드래곤 조건 → 보호막·받는 피해
func _stage_checks() -> void:
	var hp: Dictionary = {}
	var tel: Dictionary = {}
	for d: int in [D.EASY, D.NORMAL, D.HARD]:
		_use(d)
		var st: FloorStage = _make_stage(20, "C")
		st.boss.spawn_boss("green_dragon", Vector2(400, 300), 20)
		hp[d] = st.boss.max_hp
		tel[d] = st.boss._telegraph_range
		if d == D.NORMAL:
			_ok(_near(st.boss._time_limit, 480.0), "보통 드래곤 광폭화 8분")
		if d == D.EASY:
			_ok(st.boss._time_limit == 0.0, "쉬움 드래곤은 광폭화 없음")
		# 기본 파티(C등급)는 '화염 직업 B' 미달
		st._apply_challenge()
		if d == D.NORMAL:
			_ok(st.boss.shield_active and _near(st.incoming_damage_mult, 1.5), "보통 20층 C등급 파티 → 보호막, 받는 피해 ×%.2f" % st.incoming_damage_mult)
			var before: int = st.boss.hp
			st.boss.receive_hit({"damage": 1000, "from_x": 0.0, "stagger": 0.0})
			var mult: float = float(DataDB.get_tuning()["difficulty"]["shield_damage_mult"])
			_ok(before - st.boss.hp == roundi(1000 * mult), "보호막: 1000 피해 → %d" % (before - st.boss.hp))
		if d == D.EASY:
			_ok(not st.boss.shield_active and _near(st.incoming_damage_mult, 1.25), "쉬움 20층 C등급 → 보호막 없이 받는 피해 ×1.25")
		st.free()
	# 보스 HP = 표 배율(쉬움 ×0.7, 어려움 ×1.8) × 난이도·층 구간 배율 (tuning balance.boss_hp_by_difficulty)
	var fm: Dictionary = {}
	for d: int in [D.EASY, D.NORMAL, D.HARD]:
		_use(d)
		fm[d] = Combat.difficulty_floor_mult("boss_hp_by_difficulty", 20)
	var easy_want: float = 0.7 * float(fm[D.EASY]) / float(fm[D.NORMAL])
	_ok(absf(float(hp[D.EASY]) / float(hp[D.NORMAL]) - easy_want) < 0.01, "보스 HP 쉬움/보통 = %.2f (기대 %.2f)" % [float(hp[D.EASY]) / hp[D.NORMAL], easy_want])
	var hard_want: float = 1.8 * float(fm[D.HARD]) / float(fm[D.NORMAL])
	_ok(absf(float(hp[D.HARD]) / float(hp[D.NORMAL]) - hard_want) < 0.01, "보스 HP 어려움/보통 = %.2f (기대 %.2f)" % [float(hp[D.HARD]) / hp[D.NORMAL], hard_want])
	_use(D.EASY)
	var easy_s2: float = float(DataDB.get_tuning()["balance"]["boss_hp_by_difficulty"]["0"][1][1])
	_ok(is_equal_approx(Combat.difficulty_floor_mult("boss_hp_by_difficulty", 21), easy_s2), "쉬움 21층 층 구간 배율 ×%.1f" % easy_s2)
	_use(D.HARD)
	_ok(_near(tel[D.EASY].x - tel[D.NORMAL].x, 0.3) and _near(tel[D.HARD].x - tel[D.NORMAL].x, -0.2),
			"드래곤 예고: 쉬움 %.1f / 보통 %.1f / 어려움 %.1f초" % [tel[D.EASY].x, tel[D.NORMAL].x, tel[D.HARD].x])
	_use(D.NORMAL)
	var ok_st: FloorStage = _make_stage(20, "B")
	ok_st.boss.spawn_boss("green_dragon", Vector2(400, 300), 20)
	ok_st._apply_challenge()
	_ok(not ok_st.boss.shield_active and ok_st.incoming_damage_mult == 1.0, "보통 20층 B등급 파티(드워프·매직 유저 포함) → 패널티 없음")
	ok_st.free()
	var mid: FloorStage = _make_stage(10, "C")
	mid.boss.spawn_boss(String(mid.plan["boss_id"]), Vector2(400, 300), 10)
	mid._apply_challenge()
	_ok(not mid.boss.shield_active and mid.incoming_damage_mult == 1.0, "드래곤이 아닌 보스(10층)는 조건 없음")
	mid.free()
	print("[DifficultyCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


## 7단계 마무리: 다음 드래곤 도전 조건의 직업이 없으면 상점에 그 직업이 진열됨 (운에 막히지 않게)
func _shop_guarantee() -> void:
	GameState.new_profile(D.NORMAL, "fighter")   # 파이터 + 견습 검사: 화염 직업(드워프·매직 유저) 없음
	var p: Dictionary = GameState.profile
	p["highest"] = 10
	p["shop"]["tier"] = 1
	var fire: Array = DataDB.get_tuning()["difficulty"]["class_groups"]["화염 직업"]
	for i: int in 20:
		Shop.refresh_stock()
		var ok: bool = false
		for e: Dictionary in Shop.stock():
			ok = ok or (e["type"] == "character" and fire.has(String(e["id"])) and e["grade"] == "C")
		if not ok:
			_ok(false, "진열 %d번째에 화염 직업이 없음" % (i + 1))
			return
	_ok(true, "화염 직업이 없으면 상점 진열에 늘 화염 직업 C (20번 새로 진열)")
	Collection.add_char("dwarf", "B")
	_ok(not Shop.ensure_needed(20), "이미 조건을 채웠으면 진열을 안 바꿈")
	# 등급 조건 보장 (2026-12-01): 어려움 40층 "화염 직업 A + A 2명"에서 직업 칸은 채웠는데 A가 모자라면
	# 가진 직업 캐릭터 중 A에 가장 가까운 캐릭터의 직업을 A로 진열
	GameState.new_profile(D.HARD, "fighter")
	p = GameState.profile
	p["highest"] = 30
	p["shop"]["tier"] = 3
	Shop.refresh_stock()
	Collection.add_char("mage", "A")
	Collection.add_char("elf", "A")
	var dwarf: Dictionary = Collection.add_char("dwarf", "B")
	for c: Dictionary in p["chars"]:
		if c["id"] == "fighter":
			c["grade"] = "C"
	_ok(Shop.ensure_needed(40), "등급 칸 미달이면 진열을 바꿈")
	var stocked: bool = false
	for e: Dictionary in Shop.stock():
		stocked = stocked or (e["type"] == "character" and e["id"] == "dwarf" and e["grade"] == "A" and not e["sold"])
	_ok(stocked, "A에 가장 가까운 드워프 B와 같은 드워프 A를 진열")
	_ok(not Shop.ensure_needed(40), "이미 진열돼 있으면 다시 안 바꿈")
	dwarf["grade"] = "A"
	_ok(not Shop.ensure_needed(40), "조건을 채우면 진열을 안 바꿈")
	# 직업은 있는데 직업 칸 등급이 모자람: 어려움 20층 '화염 직업 A + B 1명'에 매직 유저 B → 매직 유저 A 진열
	GameState.new_profile(D.HARD, "fighter")
	p = GameState.profile
	p["highest"] = 15
	p["shop"]["tier"] = 1
	Shop.refresh_stock()
	Collection.add_char("mage", "B")
	_ok(Shop.ensure_needed(20), "화염 직업이 B뿐이면 진열을 바꿈")
	var mage_a: bool = false
	for e: Dictionary in Shop.stock():
		mage_a = mage_a or (e["type"] == "character" and e["id"] == "mage" and e["grade"] == "A" and not e["sold"])
	_ok(mage_a, "가진 화염 직업(매직 유저)을 조건 등급 A로 진열")
	GameState.profile = {}


## 체험판 모드 (기획서 9-8): 10층까지, 어려움 없음
func _demo() -> void:
	_ok(not Demo.is_demo(), "평소에는 체험판 모드 아님")
	var t: Dictionary = DataDB.get_tuning().duplicate(true)
	var full_max: int = int(t["floors"]["max_floor"])
	Demo.forced = true
	Demo.apply(t)
	_ok(int(t["floors"]["max_floor"]) == 10 and full_max > 10, "체험판: 마지막 층 %d → 10" % full_max)
	GameState.new_profile(D.NORMAL, "fighter")
	SaveManager.account["hard_unlocked"] = true
	_ok(not DifficultyRules.is_hard_unlocked(), "체험판에서는 어려움이 열리지 않음")
	SaveManager.account.erase("hard_unlocked")
	Demo.forced = false
	GameState.profile = {}
