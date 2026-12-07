extends Node
## 출진 줄 배치 (1열 근접 · 2열 보조 · 3열 후방, 2026-11-27) 점검.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/formation_check.tscn

var _fails: int = 0
var _stage: FloorStage


func _ok(cond: bool, text: String) -> void:
	print("[FormationCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_data()
	GameState.profile = {}
	GameState.current_floor = 2
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = 2
	_stage.auto_waves = false
	add_child(_stage)
	_brains()
	_stage.free()
	print("[FormationCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _data() -> void:
	_ok(Collection.row_default("fighter") == 1 and Collection.row_default("elf") == 2 and Collection.row_default("mage") == 3,
			"직업 기본 줄: 파이터 1 · 엘프 2 · 매직 유저 3")
	_ok(Collection.row_default("squire") == 1 and Collection.row_default("apprentice_mage") == 3, "하위 캐릭터는 자기 직업의 기본 줄")
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var c: Dictionary = Collection.char_by_uid(int(GameState.profile["roster"][0]))
	var seen: Array = [Collection.row_of(c)]
	for i: int in 3:
		seen.append(Collection.cycle_row(c))
	_ok(seen == [1, 2, 3, 1], "줄 바꾸기: %s" % str(seen))
	Collection.cycle_row(c)
	_ok(Collection.member_build(c)["row"] == 2, "출진할 때 줄이 같이 감 (char.row 저장)")
	for k: int in [1, 2, 3]:
		_ok(tr("ROW_%d" % k) != "ROW_%d" % k, "번역 ROW_%d = %s" % [k, tr("ROW_%d" % k)])
	_ok(tr("ROW_HINT") != "ROW_HINT", "번역 ROW_HINT")
	_grid()


## 출진 배치 3×3 칸 (세로줄 = 1·2·3열)
func _grid() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var p: Dictionary = GameState.profile
	var lead: int = int(p["roster"][0])
	var g: Array = Collection.formation_grid()
	_ok(int(g[0][0]) == lead, "처음 파이터는 1열 첫 칸")
	var start_n: int = p["roster"].size()   # 새 저장은 주 캐릭터 + 하위 캐릭터 1명
	var mage: Dictionary = Collection.add_char("mage", "C")
	var elf: Dictionary = Collection.add_char("elf", "C")
	_ok(Collection.place_in_grid(int(mage["uid"]), 3, 1) == "" and p["roster"].size() == start_n + 1 and int(Collection.formation_grid()[2][1]) == int(mage["uid"]),
			"대기 캐릭터를 3열 가운데 칸에 넣음")
	_ok(Collection.member_build(mage)["row"] == 3, "넣은 칸의 세로줄이 출진 줄 (3열)")
	# 명단 캐릭터를 다른 칸으로: 그 칸 캐릭터와 자리 바꿈
	Collection.place_in_grid(int(elf["uid"]), 2, 0)
	Collection.place_in_grid(int(mage["uid"]), 2, 0)
	g = Collection.formation_grid()
	_ok(int(g[1][0]) == int(mage["uid"]) and int(g[2][1]) == int(elf["uid"]) and Collection.row_of(elf) == 3, "칸끼리 자리 바꾸기")
	# 빈 칸이 아닌 곳에 대기 캐릭터를 넣으면 바꿔 넣음 (리더 자리면 새 캐릭터가 리더)
	var thief: Dictionary = Collection.add_char("thief", "C")
	Collection.place_in_grid(int(thief["uid"]), 1, 0)
	_ok(int(p["roster"][0]) == int(thief["uid"]) and not p["roster"].has(lead), "리더 칸에 바꿔 넣으면 새 캐릭터가 리더")
	Collection.make_leader(int(mage["uid"]))
	_ok(int(p["roster"][0]) == int(mage["uid"]), "리더로 지정")
	# 5명이 차면 빈 칸에도 못 넣음
	for id: String in ["paladin", "dwarf"]:
		var c: Dictionary = Collection.add_char(id, "C")
		Collection.place_in_grid(int(c["uid"]), 1, 2 if id == "paladin" else 1)
	var extra: Dictionary = Collection.add_char("fighter", "C")
	_ok(p["roster"].size() == 5 and Collection.place_in_grid(int(extra["uid"]), 3, 2) == "SORTIE_FULL", "5명이면 빈 칸에 더 못 넣음")
	# 칸 정보가 없는 예전 명단도 자기 줄의 빈 칸으로
	for uid: Variant in p["roster"]:
		Collection.char_by_uid(int(uid)).erase("cell")
	g = Collection.formation_grid()
	var count: int = 0
	for r: Array in g:
		for u: Variant in r:
			count += 1 if int(u) != 0 else 0
	_ok(count == 5, "칸 정보 없는 예전 명단 5명도 모두 칸에 놓임")


func _member(id: String, row: int, level: int = 30) -> Player:
	var p: Player = Player.new()
	p.setup({"id": id, "class": Collection.class_of(id), "sub": false, "level": level, "grade": "B", "stance": "attack", "row": row}, 3, _stage)
	_stage._actors.add_child(p)
	p.controls_enabled = true
	p.brain._skill_timer = 999.0   # 자리·기본 공격만 보려고 스킬은 잠시 막음
	return p


## n번 생각시켜 기본 공격 횟수와 마지막 이동 방향
func _run(p: Player, n: int) -> Array:
	var hits: int = 0
	var mx: float = 0.0
	for i: int in n:
		var out: Dictionary = p.brain.think(0.1)
		if out["just"].has("attack_light"):
			hits += 1
		mx = out["move"].x
	return [hits, mx]


func _brains() -> void:
	_stage.breakables.clear()   # 상자 부수러 가는 행동이 자리 점검에 끼지 않게
	var leader: Player = _stage.leader
	leader.position = Vector2(150, 290)
	var front: Player = _member("fighter", 1)
	var mid: Player = _member("elf", 2)
	var rear: Player = _member("mage", 3)
	_ok(front.row == 1 and mid.row == 2 and rear.row == 3, "Player.row가 출진 정보에서 옴")
	var m: Monster = _stage._monster_pool.acquire(true) as Monster
	m.spawn("1", Vector2(420, 290), 2)
	m.set_process(false)
	m.set_physics_process(false)
	# 적에게서 100px: 1열은 다가가고, 3열(130px에 섬)은 물러남
	for p: Player in [front, mid, rear]:
		p.position = Vector2(320, 290)
	_ok(_run(front, 1)[1] > 0.0, "1열: 적에게 다가감")
	_ok(_run(rear, 1)[1] < 0.0, "3열: 적과 거리를 벌림 (%dpx에 섬)" % int(rear.brain._row["distance"]))
	# 2열 근접 직업(팔라딘)이 제자리(75px)에 서 있으면 기본 공격은 안 함
	var mid_melee: Player = _member("paladin", 2)
	mid_melee.position = Vector2(420 - float(mid_melee.brain._row["distance"]), 290 - 4)
	_ok(_run(mid_melee, 20)[0] == 0, "2열 근접 직업: 떨어져 서서 기본 공격 안 함")
	# 2026-12-06 원거리 직업(엘프)은 2열이어도 자기 거리(원거리 띠 + 몸 반폭)에서 기본 공격(화살)을 쏨
	var want: float = float(DataDB.get_tuning()["combat_range"]["bands"]["ranged"]["distance"]) + m.body_half()
	mid.position = Vector2(420 - want, 290 - 4)
	mid.facing = 1
	_ok(_run(mid, 20)[0] > 0, "2열 원거리 직업: %dpx에서 활을 쏨" % int(want))
	# 1열이 붙으면 기본 공격
	front.position = Vector2(420 - 24, 290)
	_ok(_run(front, 20)[0] > 0, "1열: 붙어서 기본 공격")
	# 3열도 적이 바짝 붙으면 버티며 침
	rear.position = Vector2(420 - 24, 290)
	rear.facing = 1
	_ok(_run(rear, 20)[0] > 0, "3열: 적이 바짝 붙으면 기본 공격으로 버팀")
	# 스킬: 줄 역할에 맞는 종류부터
	for p: Player in [front, rear]:
		p.mp = 999.0
		p.cooldowns = {}
	var kinds_ok: bool = true
	var seen: Dictionary = {}
	for i: int in 30:
		var s: String = rear.brain._pick_skill(_stage, m, 130.0, 2.0)
		if s != "" and s != "ultimate":
			var kind: String = Skills.cfg(rear.skills[s]["id"]).get("kind", "")
			seen[kind] = true
			kinds_ok = kinds_ok and kind in rear.brain._row["skill_kinds"]
	_ok(kinds_ok and not seen.is_empty(), "3열 매직 유저: 후방 스킬만 %s" % str(seen.keys()))
	seen = {}
	kinds_ok = true
	for i: int in 30:
		var s: String = front.brain._pick_skill(_stage, m, 20.0, 2.0)
		if s != "" and s != "ultimate":
			var kind: String = Skills.cfg(front.skills[s]["id"]).get("kind", "")
			seen[kind] = true
			kinds_ok = kinds_ok and kind in front.brain._row["skill_kinds"]
	_ok(kinds_ok and not seen.is_empty(), "1열 파이터: 근접 스킬만 %s" % str(seen.keys()))
	# 적이 없을 때: 리더가 3열이면 1열 동료는 리더보다 앞에 섬
	_stage._monster_pool.release(m)
	leader.row = 3
	leader.facing = 1
	front.position = leader.position
	_ok(_run(front, 1)[1] > 0.0, "리더가 3열이면 1열 동료는 리더 앞으로")
	rear.position = leader.position + Vector2(60, 0)
	leader.row = 1
	_ok(_run(rear, 1)[1] < 0.0, "리더가 1열이면 3열 동료는 리더 뒤로")
