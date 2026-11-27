extends Node
## 장비 추가 옵션 점검 (기획서 2-1 '장비 추가 옵션'): 등급별 개수, 고유 효과, 합성 때 채우기, 옛 저장 채우기,
## 능력치 반영, 받는 피해 감소·버티기·필살기 시작, 빈사 적 추가 피해, 로비 표시.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/option_check.tscn

var _fails: int = 0
var _stage: FloorStage


func _ok(cond: bool, text: String) -> void:
	print("[OptionCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	GameState.profile["gold"] = 1000000
	_counts()
	_fusion_fill()
	_old_save()
	_stats()
	_in_battle()
	await _lobby()
	GameState.profile = {}
	print("[OptionCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _ids(it: Dictionary) -> Array:
	var out: Array = []
	for o: Dictionary in it["opts"]:
		out.append(o["id"])
	return out


func _counts() -> void:
	var want: Dictionary = {"C": 0, "B": 1, "A": 2, "S": 3, "SS": 3, "SSS": 4}
	var ok: bool = true
	for g: String in want:
		ok = ok and EquipOptions.count_for(g) == int(want[g]) and EquipOptions.has_unique(g) == (g in ["SS", "SSS"])
	_ok(ok, "옵션 개수 0·1·2·3·3·4, 고유 효과는 전설·신화만 (grades.csv)")
	var pools: Dictionary = EquipOptions.cfg()["pools"]
	var w: Dictionary = Collection.add_item("longsword", "A")
	var in_range: bool = true
	for o: Dictionary in w["opts"]:
		var r: Array = pools["weapon"][o["id"]]
		in_range = in_range and int(o["value"]) >= int(r[0]) and int(o["value"]) <= int(r[1])
	var ids: Array = _ids(w)
	_ok(w["opts"].size() == 2 and ids[0] != ids[1] and in_range and String(w.get("unique", "")) == "",
			"희귀 무기: 무기 옵션 2개, 겹치지 않음, 범위 안 (%s)" % EquipOptions.line(w))
	var a: Dictionary = Collection.add_item("plate_armor", "SS")
	var r: Dictionary = Collection.add_item("ring", "SSS")
	_ok(a["opts"].size() == 3 and a["unique"] == "last_stand" and pools["armor"].has(_ids(a)[0]), "전설 방어구: 3개 + 고유 '버티기'")
	_ok(r["opts"].size() == 4 and r["unique"] == "ult_start" and pools["ring"].has(_ids(r)[0]), "신화 반지: 4개 + 고유 '필살기 시작'")
	_ok(Collection.add_item("longsword", "C")["opts"].is_empty(), "일반 장비는 옵션 없음")
	_ok(EquipOptions.line(a).contains(tr("OPT_UNIQUE_LAST_STAND")), "옵션 글: %s" % EquipOptions.line(a))


func _fusion_fill() -> void:
	var t: Dictionary = Collection.add_item("mace", "A")
	var m: Dictionary = Collection.add_item("mace", "A")
	var before: Array = t["opts"].duplicate(true)
	t["fusion"] = 0.96   # A 재료 1개 = 5%: 막대가 거의 찬 상태에서
	var res: Dictionary = Fusion.apply(t, m, false)
	_ok(res["grade_up"] and t["grade"] == "S" and t["opts"].size() == 3 and t["opts"].slice(0, 2) == before,
			"합성으로 희귀 → 영웅: 기존 옵션 2개는 그대로 + 1개 추가")
	var s: Dictionary = Collection.add_item("mace", "S")
	t["fusion"] = 0.98   # S 재료 1개 = 3%
	s["grade"] = "S"
	res = Fusion.apply(t, Collection.add_item("mace", "S"), false)
	_ok(res["grade_up"] and t["grade"] == "SS" and t["opts"].size() == 3 and t["unique"] == "execute", "영웅 → 전설: 개수는 3 그대로, 고유 효과 붙음")


func _old_save() -> void:
	var data: Dictionary = GameState.profile.duplicate(true)
	data["items"].append({"uid": 9999, "kind": "longsword", "grade": "S", "enh": 0, "enh_exp": 0, "fusion": 0.0, "element": "", "owner": 0})
	GameState.load_profile(data)
	var it: Dictionary = Collection.item_by_uid(9999)
	_ok(it.get("opts", []).size() == 3, "옵션 없던 옛 저장 장비는 불러올 때 채움")


func _stats() -> void:
	var row: Dictionary = DataDB.get_row("class_base_stats", "class", "fighter")
	var plain: Dictionary = {"level": 10, "grade": "B", "weapon": {"kind": "longsword", "grade": "B", "enh": 0},
			"armor": {"kind": "plate_armor", "grade": "B", "enh": 0}}
	var opt: Dictionary = plain.duplicate(true)
	opt["weapon"]["opts"] = [{"id": "attack_pct", "value": 10}, {"id": "crit_rate", "value": 4}]
	opt["armor"]["opts"] = [{"id": "hp_pct", "value": 10}, {"id": "def_pct", "value": 10}]
	var a: Dictionary = Combat.member_stats(row, plain)
	var b: Dictionary = Combat.member_stats(row, opt)
	_ok(is_equal_approx(b["phys_attack"], a["phys_attack"] * 1.1) and is_equal_approx(b["crit_rate"], a["crit_rate"] + 0.04),
			"공격력 +10%%·치명타 +4%%: 물공 %.0f → %.0f" % [a["phys_attack"], b["phys_attack"]])
	_ok(absi(int(b["max_hp"]) - roundi(float(a["max_hp"]) * 1.1)) <= 1 and is_equal_approx(b["defense"], a["defense"] * 1.1),
			"HP +10%%·방어 +10%%: HP %d → %d" % [a["max_hp"], b["max_hp"]])


func _in_battle() -> void:
	GameState.current_floor = 20
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = 20
	_stage.auto_waves = false
	add_child(_stage)
	var tough: Player = _player({"armor": {"kind": "plate_armor", "grade": "SS", "enh": 0, "unique": "last_stand",
			"opts": [{"id": "dmg_taken", "value": 5}, {"id": "poise", "value": 20}]},
			"ring": {"kind": "ring", "grade": "SS", "enh": 0, "element": "fire", "unique": "ult_start",
			"opts": [{"id": "cooldown", "value": 5}]}})
	var base: Player = _player({})
	_ok(is_equal_approx(tough.ult, float(EquipOptions.unique_cfg("ult_start")["value"])) and base.ult == 0.0, "반지 고유: 필살기 게이지 %.0f로 시작" % tough.ult)
	_ok(is_equal_approx(tough.poise, base.poise * 1.2) and is_equal_approx(tough.cooldown_mult, base.cooldown_mult * 0.95), "강인도 +20%, 쿨타임 -5%")
	tough.receive_hit({"damage": 100, "element": "physical", "from_x": 0.0, "attacker": null})
	_ok(tough.max_hp - tough.hp == 95, "받는 피해 -5%%: 100 → %d" % (tough.max_hp - tough.hp))
	tough.invulnerable_until = 0.0
	tough.receive_hit({"damage": 99999, "element": "physical", "from_x": 0.0, "attacker": null})
	_ok(tough.hp == 1 and not tough.is_dead and not tough.last_stand_ready, "방어구 고유: 쓰러질 피해를 HP 1로 버팀")
	tough.invulnerable_until = 0.0
	tough.receive_hit({"damage": 99999, "element": "physical", "from_x": 0.0, "attacker": null})
	_ok(tough.is_dead, "버티기는 층마다 한 번")
	var striker: Player = _player({"weapon": {"kind": "longsword", "grade": "SS", "enh": 0, "unique": "execute",
			"opts": [{"id": "skill_dmg", "value": 10}]}})
	var m: Monster = _stage.spawn_monster_at(Vector2(320, 280), 1000)
	var u: Dictionary = EquipOptions.unique_cfg("execute")
	_ok(is_equal_approx(striker.option_damage_mult(m, "physical", ""), 1.0) and is_equal_approx(striker.option_damage_mult(m, "physical", "slash"), 1.1),
			"스킬 피해 +10%는 스킬에만")
	m.hp = roundi(1000.0 * float(u["threshold"]))
	_ok(is_equal_approx(striker.option_damage_mult(m, "physical", ""), 1.0 + float(u["value"]) / 100.0), "무기 고유: HP %.0f%% 이하 적에게 +%d%%" % [float(u["threshold"]) * 100.0, int(u["value"])])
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


func _lobby() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var c: Dictionary = Collection.char_by_uid(int(GameState.profile["roster"][0]))
	var w: Dictionary = Collection.add_item("longsword", "A")
	Collection.equip(int(c["uid"]), int(w["uid"]))
	var lobby: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	add_child(lobby)
	await get_tree().process_frame
	lobby.set("_char_uid", int(c["uid"]))
	lobby.call("_set_tab", "chars")
	await get_tree().process_frame
	_ok(_has_text(lobby, EquipOptions.line(w)), "캐릭터 화면 장비 칸 밑에 옵션 글")
	await get_tree().process_frame
	lobby.free()


func _has_text(n: Node, t: String) -> bool:
	if n is Label and (n as Label).text.contains(t):
		return true
	for ch: Node in n.get_children():
		if _has_text(ch, t):
			return true
	return false
