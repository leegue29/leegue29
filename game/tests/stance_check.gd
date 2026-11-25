extends Node
## AI 성향(기획서 2-7)·파괴 오브젝트(4-1) 점검.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/stance_check.tscn

var _fails: int = 0
var _stage: FloorStage


func _ok(cond: bool, text: String) -> void:
	print("[StanceCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_stance_data()
	GameState.profile = {}
	_stage = _make_stage(2)
	_brains()
	_breakables()
	_stage.free()
	var boss_floor: FloorStage = _make_stage(10)
	_ok(boss_floor.breakables.is_empty(), "중간보스 층(10층)엔 파괴 오브젝트 없음")
	boss_floor.free()
	print("[StanceCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _make_stage(floor_num: int) -> FloorStage:
	GameState.current_floor = floor_num
	var st: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	st.floor_override = floor_num
	st.auto_waves = false
	add_child(st)
	return st


func _stance_data() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var c: Dictionary = Collection.char_by_uid(int(GameState.profile["roster"][0]))
	var seen: Array = [Collection.stance_of(c)]
	for i: int in 3:
		seen.append(Collection.cycle_stance(c))
	_ok(seen == ["attack", "defend", "support", "attack"], "성향 바꾸기: %s" % str(seen))
	Collection.cycle_stance(c)
	_ok(Collection.member_build(c)["stance"] == "defend", "출진할 때 성향이 같이 감 (char.stance 저장)")
	for k: String in ["ATTACK", "DEFEND", "SUPPORT"]:
		_ok(tr("STANCE_" + k) != "STANCE_" + k, "번역 STANCE_%s = %s" % [k, tr("STANCE_" + k)])


func _member(id: String, stance: String, level: int = 10, grade: String = "C") -> Player:
	var p: Player = Player.new()
	p.setup({"id": id, "class": Collection.class_of(id), "sub": false, "level": level, "grade": grade, "stance": stance}, 3, _stage)
	_stage._actors.add_child(p)
	p.controls_enabled = true
	return p


func _monster(pos: Vector2) -> Monster:
	var m: Monster = _stage._monster_pool.acquire(true) as Monster
	m.spawn("1", pos, 2)
	return m


func _brains() -> void:
	var leader: Player = _stage.leader
	leader.position = Vector2(200, 290)
	var atk: Player = _member("fighter", "attack")
	var dfn: Player = _member("fighter", "defend")
	var sup: Player = _member("paladin", "support", 30, "B")
	_ok(is_equal_approx(float(dfn.brain._st["guard_chance"]), 0.6) and float(atk.brain._st["guard_chance"]) < 0.6, "방어형은 가드를 더 자주 (%.1f)" % dfn.brain._st["guard_chance"])
	# 멀리 있는 적: 공격형은 쫓고 방어형은 리더 곁에 남음
	var far: Monster = _monster(Vector2(560, 290))
	atk.position = Vector2(220, 290)
	dfn.position = Vector2(220, 290)
	_ok(atk.brain._pick_target(_stage) == far and dfn.brain._pick_target(_stage) == null, "리더에게서 먼 적: 공격형은 쫓고 방어형은 리더 곁")
	# 리더 가까이 온 적: 방어형은 리더에게 붙은 적을 노림
	var near_leader: Monster = _monster(Vector2(250, 292))
	dfn.position = Vector2(540, 290)
	atk.position = Vector2(540, 290)
	_ok(dfn.brain._pick_target(_stage) == near_leader and atk.brain._pick_target(_stage) == far, "방어형은 리더 곁의 적, 공격형은 자기 곁의 적")
	# 지원형: HP가 낮으면 물러나 기본 공격은 안 함
	sup.position = near_leader.position + Vector2(-20, 0)
	sup.hp = int(sup.max_hp * 0.3)
	var hits: int = 0
	for i: int in 30:
		var out: Dictionary = sup.brain.think(0.1)
		if out["just"].has("attack_light"):
			hits += 1
	_ok(hits == 0, "지원형 HP 30%: 물러나며 기본 공격 안 함")
	# 지원형: 회복·버프 스킬 먼저
	sup.hp = sup.max_hp
	leader.hp = int(leader.max_hp * 0.3)
	sup.mp = 999.0
	var picks: Dictionary = {}
	for i: int in 20:
		var s: String = sup.brain._pick_skill(_stage, near_leader, 20.0, 2.0)
		picks[s] = true
	var only_support: bool = true
	for s: String in picks:
		var kind: String = Skills.cfg(sup.skills[s]["id"]).get("kind", "") if sup.skills.has(s) else ""
		only_support = only_support and kind in ["heal", "buff"]
	_ok(only_support and not picks.is_empty(), "지원형은 회복·버프 스킬부터: %s" % str(picks.keys()))
	leader.hp = leader.max_hp
	for m: Monster in [far, near_leader]:
		_stage._monster_pool.release(m)


func _breakables() -> void:
	var bs: Array[Breakable] = _stage.breakables
	_ok(bs.size() >= 2, "2층(일반)에 파괴 오브젝트 %d개" % bs.size())
	var enemies_before: int = _stage.enemies().size()
	_ok(enemies_before == 0, "파괴 오브젝트는 적 목록에 안 들어감 (웨이브 클리어에 영향 없음)")
	var leader: Player = _stage.leader
	# 상자: 두 번 쳐야 부서지고, 포션 +1
	var crate: Breakable = Breakable.new()
	crate.setup(_stage, "crate", Vector2(300, 290))
	crate.cfg = crate.cfg.duplicate(true)
	crate.cfg["drops"] = {"potion": 1.0}
	_stage._actors.add_child(crate)
	crate.smashed.connect(_stage._on_smashed)
	var pot: int = _stage.potions_left
	_stage.deal_hit(leader, crate, {"coef": 1.0})
	var after_one: bool = not crate.is_dead
	_stage.deal_hit(leader, crate, {"coef": 1.0})
	_ok(after_one and crate.is_dead and not crate.visible and _stage.potions_left == pot + 1, "상자: 두 번에 부서짐 → 포션 +1")
	# 상자: 금화
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var gold: int = int(GameState.profile["gold"])
	var crate2: Breakable = Breakable.new()
	crate2.setup(_stage, "crate", Vector2(320, 290))
	crate2.cfg = crate2.cfg.duplicate(true)
	crate2.cfg["drops"] = {"gold": 1.0}
	_stage._actors.add_child(crate2)
	crate2.smashed.connect(_stage._on_smashed)
	crate2.take_hit(leader)
	crate2.take_hit(leader)
	var want: int = int(crate2.cfg["gold_base"]) + int(crate2.cfg["gold_per_floor"]) * 2
	_ok(int(GameState.profile["gold"]) == gold + want, "상자: 금화 +%d" % want)
	GameState.profile = {}
	# 화약통: 터지면 주변 적에게 피해
	var barrel: Breakable = Breakable.new()
	barrel.setup(_stage, "barrel", Vector2(400, 290))
	_stage._actors.add_child(barrel)
	barrel.smashed.connect(_stage._on_smashed)
	var m: Monster = _monster(Vector2(430, 292))
	var far: Monster = _monster(Vector2(600, 292))
	var hp_near: int = m.hp
	var hp_far: int = far.hp
	leader.controlled = true
	_stage.deal_hit(leader, barrel, {"coef": 1.0})
	_ok(barrel.is_dead and m.hp < hp_near and far.hp == hp_far, "화약통: 한 번에 터져 곁의 적 피해 %d, 먼 적은 그대로" % (hp_near - m.hp))
