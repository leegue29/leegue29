extends Node
## 각성 ★(기획서 8-4)과 신화 세트(기획서 6-2) 점검.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/mythic_check.tscn

var _fails: int = 0
var _stage: FloorStage


func _ok(cond: bool, text: String) -> void:
	print("[MythicCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_awakening()
	_shards()
	_craft()
	_set_effects()
	await _lobby()
	_save_roundtrip()
	GameState.profile = {}
	GameState.difficulty = GameState.Difficulty.NORMAL
	print("[MythicCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _new(diff: GameState.Difficulty) -> void:
	GameState.new_profile(diff, "fighter")
	GameState.profile["gold"] = 1000000


# ---------------------------------------------------------------- 각성

func _awakening() -> void:
	_ok(is_equal_approx(Grades.star_mult(1), 2.6) and is_equal_approx(Grades.star_mult(5), 3.8), "★1 배율 2.6, ★5 배율 3.8 (awakening.csv)")
	_ok(is_equal_approx(Grades.stat_mult_of("SSS", 0), 2.3) and is_equal_approx(Grades.stat_mult_of("SS", 3), 1.9), "별 없으면 등급 배율 그대로, SSS 아니면 별 무시")
	# 보통: SSS가 끝
	_new(GameState.Difficulty.NORMAL)
	var a: Dictionary = Collection.add_char("fighter", "SSS")
	var b: Dictionary = Collection.add_char("fighter", "SSS")
	var pv: Dictionary = Fusion.preview(a, b, true)
	_ok(not pv["ok"] and pv["reason"] == "FUSION_MAX" and not Grades.awakening_open(), "보통에서는 SSS 다음 각성이 안 열림")
	# 어려움: SSS + 같은 캐릭터 SSS = ★1
	_new(GameState.Difficulty.HARD)
	a = Collection.add_char("fighter", "SSS")
	b = Collection.add_char("fighter", "SSS")
	var c: Dictionary = Collection.add_char("fighter", "SS")
	var other: Dictionary = Collection.add_char("elf", "SSS")
	pv = Fusion.preview(a, b, true)
	_ok(pv["ok"] and is_equal_approx(pv["gain"], 0.05) and int(pv["cost"]) == Grades.awaken_cost(0), "어려움: SSS + 같은 캐릭터 SSS → 5%%, 금화 %d" % int(pv["cost"]))
	a["fusion"] = 0.99   # 막대가 거의 찬 상태에서 마지막 1개
	var before: Dictionary = Combat.member_stats(DataDB.get_row("class_base_stats", "class", "fighter"), Collection.member_build(a))
	var gold0: int = int(GameState.profile["gold"])
	var r: Dictionary = Fusion.apply(a, b, true)
	_ok(r["ok"] and r["star_up"] and a["grade"] == "SSS" and int(a["stars"]) == 1, "합성 → SSS★1 (등급은 SSS 그대로)")
	_ok(gold0 - int(GameState.profile["gold"]) == Grades.awaken_cost(0), "각성 금화 빠짐")
	var after: Dictionary = Combat.member_stats(DataDB.get_row("class_base_stats", "class", "fighter"), Collection.member_build(a))
	_ok(float(after["phys_attack"]) > float(before["phys_attack"]) and int(after["max_hp"]) > int(before["max_hp"]),
			"★1 능력치 상승: 물공 %.0f → %.0f" % [before["phys_attack"], after["phys_attack"]])
	_ok(Grades.label_of(a, false).ends_with("★1"), "등급 표시에 별: %s" % Grades.label_of(a, false))
	# 합성치 계산: 한 단계 낮을 때마다 절반 (★1 기준 SSS = 1단계 낮음, SS = 2단계)
	var s2: Dictionary = Collection.add_char("fighter", "SSS")
	_ok(is_equal_approx(Fusion.preview(a, s2, true)["gain"], 0.025), "★1 + SSS(한 단계 낮음) = 5% × 0.5")
	_ok(is_equal_approx(Fusion.preview(a, c, true)["gain"], 0.0125), "★1 + SS(두 단계 낮음) = 5% × 0.25")
	_ok(Fusion.preview(a, other, true)["gain"] < 0.025, "다른 캐릭터 재료는 더 적게 (%.2f%%)" % (Fusion.preview(a, other, true)["gain"] * 100.0))
	_ok(int(Fusion.preview(a, s2, true)["cost"]) == Grades.awaken_cost(1), "★1 → ★2 비용 %d" % Grades.awaken_cost(1))
	a["stars"] = Grades.max_stars()
	pv = Fusion.preview(a, s2, true)
	_ok(not pv["ok"] and pv["reason"] == "FUSION_MAX_STARS", "★5에서 멈춤")
	# 장비도 같은 방식
	var w1: Dictionary = Collection.add_item("longsword", "SSS")
	var w2: Dictionary = Collection.add_item("longsword", "SSS")
	var v0: float = Collection.item_value(40.0, "SSS", 0, 0)
	w1["fusion"] = 0.99
	r = Fusion.apply(w1, w2, false)
	_ok(r["star_up"] and int(w1["stars"]) == 1 and Collection.item_value(40.0, "SSS", 0, 1) > v0, "장비 SSS + SSS → 신화★1, 공격력 상승")


# ---------------------------------------------------------------- 조각

func _shards() -> void:
	_new(GameState.Difficulty.EASY)
	_ok(Mythic.shard_range() == Vector2i(1, 2) and not Mythic.roll_shards(20).is_empty(), "쉬움: 조각 1~2개")
	_new(GameState.Difficulty.NORMAL)
	_ok(Mythic.shard_range() == Vector2i(1, 3), "보통: 1~3개")
	_ok(Mythic.set_of_floor(20) == "jade" and Mythic.set_of_floor(40) == "silver" and Mythic.set_of_floor(21) == "", "20층 비취, 40층 은빛, 다른 층은 없음")
	var got: Dictionary = Mythic.roll_shards(20)
	_ok(got.get("set", "") == "jade" and int(got["amount"]) >= 1 and int(got["amount"]) <= 3 and Mythic.shards("jade") == int(got["amount"]),
			"20층 재도전: 비취 조각 +%d" % int(got.get("amount", 0)))
	_ok(Mythic.roll_shards(21).is_empty(), "드래곤 층이 아니면 조각 없음")
	_new(GameState.Difficulty.HARD)
	var lo: int = 99
	var hi: int = 0
	for i: int in 200:
		var n: int = int(Mythic.roll_shards(40)["amount"])
		lo = mini(lo, n)
		hi = maxi(hi, n)
	_ok(Mythic.shard_range() == Vector2i(2, 5) and lo == 2 and hi == 5, "어려움: 2~5개 (200번: %d~%d)" % [lo, hi])
	_ok(Mythic.set_element("jade") == "poison" and Mythic.set_element("silver") == "ice", "세트 속성 = 드래곤 속성 (dragons.csv)")
	_ok(Mythic.available_sets() == ["jade", "silver"], "지금 40층까지라 세트 2종만: %s" % str(Mythic.available_sets()))


# ---------------------------------------------------------------- 만들기

func _craft() -> void:
	_new(GameState.Difficulty.NORMAL)
	var costs: Array = []
	for sid: String in ["jade", "silver", "crimson", "abyss", "obsidian", "dawn"]:
		costs.append(Mythic.craft_cost(sid))
	_ok(costs == [10, 15, 20, 25, 30, 30], "만드는 데 드는 조각: 20층 10 · 60층 20 · 최대 30 %s" % str(costs))
	Mythic.add_shards("jade", Mythic.craft_cost("jade") - 1)
	_ok(Mythic.craft_block("jade") == "MYTHIC_NO_SHARDS" and Mythic.craft("jade", "fighter", "weapon").is_empty(), "조각 하나 모자라면 못 만듦")
	Mythic.add_shards("jade", 1)
	var w: Dictionary = Mythic.craft("jade", "fighter", "weapon")
	var t: Dictionary = DataDB.get_tuning()
	_ok(w.get("kind", "") == t["class_weapon"]["fighter"] and w["grade"] == "SSS" and w["set"] == "jade" and Mythic.shards("jade") == 0,
			"조각 30개 → 파이터 무기 신화 비취 (%s)" % Collection.item_name(w))
	Mythic.add_shards("jade", 60)
	var ar: Dictionary = Mythic.craft("jade", "elf", "armor")
	var ring: Dictionary = Mythic.craft("jade", "elf", "ring")
	_ok(ar["kind"] == t["class_armor"]["elf"] and ring["kind"] == "ring" and ring["element"] == "poison", "방어구는 직업 전용, 반지는 세트 속성(독)")
	_ok(Collection.item_name(w).begins_with(tr("SET_JADE")), "이름에 세트 이름: %s" % Collection.item_name(w))


# ---------------------------------------------------------------- 세트 효과

func _set_effects() -> void:
	var two: Dictionary = {"weapon": {"set": "jade"}, "armor": {"set": "jade"}, "ring": {"set": "silver"}}
	var bo: Dictionary = Mythic.bonuses(two)
	_ok(is_equal_approx(float(bo["resist"].get("poison", 0.0)), 0.3) and not bo["resist"].has("ice") and bo["on_hit"].is_empty(),
			"비취 2부위: 독 저항 30%, 3세트 효과 없음")
	var three: Dictionary = {"weapon": {"set": "silver"}, "armor": {"set": "silver"}, "ring": {"set": "silver"}}
	bo = Mythic.bonuses(three)
	_ok(bo["resist"].has("ice") and bo["on_hit"].size() == 1 and bo["on_hit"][0]["status"] == "freeze", "은빛 3부위: 냉기 저항 + 공격에 빙결")
	_ok(is_equal_approx(Mythic.resist_mult({"poison": 0.3}, "fire|poison"), 0.7), "여러 속성 공격은 가장 큰 저항")
	# 실제 전투: 받는 피해와 3세트 상태이상
	_new(GameState.Difficulty.NORMAL)
	GameState.current_floor = 20
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = 20
	_stage.auto_waves = false
	add_child(_stage)
	var plain: Player = _player({})
	var jade: Player = _player({"weapon": {"kind": "longsword", "grade": "B", "enh": 0, "set": "jade"},
			"armor": {"kind": DataDB.get_tuning()["class_armor"]["fighter"], "grade": "B", "enh": 0, "set": "jade"}})
	plain.receive_hit({"damage": 100, "element": "poison", "from_x": 0.0, "attacker": null})
	jade.receive_hit({"damage": 100, "element": "poison", "from_x": 0.0, "attacker": null})
	_ok(plain.max_hp - plain.hp == 100 and jade.max_hp - jade.hp == 70, "독 피해 100 → 비취 2세트 70 (보통 %d)" % (plain.max_hp - plain.hp))
	jade.hp = jade.max_hp
	jade.receive_hit({"damage": 100, "element": "fire", "from_x": 0.0, "attacker": null})
	_ok(jade.max_hp - jade.hp == 100, "다른 속성은 그대로")
	var m: Monster = _stage.spawn_monster_at(Vector2(320, 280), 100000)
	jade.set_on_hit = [{"status": "poison", "stacks": 1, "chance": 1.0}]
	_stage.deal_hit(jade, m, {"coef": 1.0, "element": "physical"})
	_ok(m.status.has("poison"), "3세트 효과: 공격이 맞으면 중독")
	plain.set_on_hit = []
	m.status.clear_all()
	_stage.deal_hit(plain, m, {"coef": 1.0, "element": "physical"})
	_ok(not m.status.has("poison"), "세트가 없으면 안 걸림")
	# 쌓는 상한·간격 (7-17): 상한 1이면 이미 1중첩인 적에게는 더 안 쌓음, 간격 안에는 안 걸림
	jade.set_on_hit = [{"status": "poison", "stacks": 1, "chance": 1.0, "stack_cap": 1, "cooldown": 1.5}]
	jade.set_proc_next = {}
	for i: int in 5:
		_stage.deal_hit(jade, m, {"coef": 1.0, "element": "physical"})
		jade.set_proc_next = {}
	_ok(m.status.stacks("poison") == 1, "3세트 독은 1중첩까지 (5번 쳐도 %d)" % m.status.stacks("poison"))
	m.status.clear_all()
	_stage.deal_hit(jade, m, {"coef": 1.0, "element": "physical"})
	m.status.clear_all()
	_stage.deal_hit(jade, m, {"coef": 1.0, "element": "physical"})
	_ok(not m.status.has("poison"), "한 번 걸면 1.5초 동안은 안 걸림")
	jade.clock += 1.6
	_stage.deal_hit(jade, m, {"coef": 1.0, "element": "physical"})
	_ok(m.status.has("poison"), "간격이 지나면 다시 걸림")
	_stage.free()
	_stage = null


func _player(gear: Dictionary) -> Player:
	var p: Player = Player.new()
	var build: Dictionary = {"id": "fighter", "class": "fighter", "level": 10, "grade": "B"}
	build.merge(gear)
	p.setup(build, 0, _stage)
	_stage._actors.add_child(p)
	p.position = Vector2(300, 280)
	p.controls_enabled = false
	return p


# ---------------------------------------------------------------- 로비

func _lobby() -> void:
	_new(GameState.Difficulty.NORMAL)
	Mythic.add_shards("silver", Mythic.craft_cost("silver"))   # 딱 한 부위 만큼
	var lobby: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	add_child(lobby)
	await get_tree().process_frame
	lobby.call("_set_tab", "fusion")
	await get_tree().process_frame
	lobby.call("_fusion_mythic_mode")
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("SET_JADE")) and _has_text(lobby, tr("MYTHIC_SHARDS") % [Mythic.craft_cost("silver"), Mythic.craft_cost("silver")]), "로비 합성 탭에 신화 세트 화면")
	lobby.call("_cycle_mythic_class")
	await get_tree().process_frame
	var cls: String = String(lobby.get("_mythic_class"))
	var n0: int = GameState.profile["items"].size()
	lobby.call("_craft_mythic", "silver", "armor")
	await get_tree().process_frame
	var it: Dictionary = GameState.profile["items"][-1]
	_ok(GameState.profile["items"].size() == n0 + 1 and it["set"] == "silver" and it["kind"] == DataDB.get_tuning()["class_armor"][cls],
			"로비에서 직업(%s) 바꿔 은빛 방어구 만들기" % cls)
	lobby.call("_craft_mythic", "silver", "armor")
	await get_tree().process_frame
	_ok(GameState.profile["items"].size() == n0 + 1, "조각이 모자라면 안 만들어짐")
	await get_tree().process_frame
	lobby.free()


func _has_text(n: Node, t: String) -> bool:
	if n is Label and (n as Label).text.contains(t):
		return true
	if n is Button and (n as Button).text.contains(t):
		return true
	for c: Node in n.get_children():
		if _has_text(c, t):
			return true
	return false


# ---------------------------------------------------------------- 저장

func _save_roundtrip() -> void:
	_new(GameState.Difficulty.HARD)
	var c: Dictionary = Collection.add_char("mage", "SSS")
	c["stars"] = 3
	Mythic.add_shards("jade", 2)
	var it: Dictionary = Mythic.craft("jade", "mage", "ring")
	Mythic.add_shards("jade", Mythic.craft_cost("jade"))
	it = Mythic.craft("jade", "mage", "ring")
	SaveManager.save_current()
	GameState.load_profile(SaveManager.load_slot(int(GameState.difficulty)))
	var c2: Dictionary = Collection.char_by_uid(int(c["uid"]))
	var it2: Dictionary = Collection.item_by_uid(int(it["uid"]))
	_ok(int(c2.get("stars", 0)) == 3 and it2.get("set", "") == "jade" and Mythic.shards("jade") == 2, "저장·불러오기 뒤에도 별·세트·조각 유지")
