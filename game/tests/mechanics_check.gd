extends Node
## 4단계 조작·규칙 점검: 가드, 가드 파괴, 잡기·던지기, 대시 공격, 강인도, 상태이상, 리더 교체·자동 교체, 전멸.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/mechanics_check.tscn

var _stage: FloorStage
var _results: Array[String] = []
var _fails: int = 0
var _steps: Array[Callable] = []
var _wait: int = 0
var _step: int = -1
var _ctx: Dictionary = {}


func _ready() -> void:
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.auto_waves = false
	_stage.roster_override = ["fighter", "mage", "dwarf"]
	add_child(_stage)
	_steps = [_guard_setup, _guard_check, _break_setup, _break_check, _grab_setup, _grab_press, _grab_throw, _grab_check,
			_dash_setup, _dash_tap2, _dash_attack, _dash_check, _poise_check, _status_setup, _status_check, _freeze_guard, _hazard_escape,
			_swap_setup, _swap_check, _swap_again, _auto_swap, _wipe]


func _physics_process(_delta: float) -> void:
	if _wait > 0:
		_wait -= 1
		return
	if not _ctx.get("keys", false):
		for a: String in ["move_left", "move_right", "attack_light", "attack_heavy", "guard", "swap_next"]:
			Input.action_release(a)
	_step += 1
	if _step >= _steps.size():
		_finish()
		return
	_steps[_step].call()


func _ok(cond: bool, text: String) -> void:
	_results.append("%s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _fighter() -> Player:
	return _stage.party[0]


func _reset_all() -> void:
	for p: Player in _stage.party:
		p.controls_enabled = p == _fighter()
		p.position = Vector2(40, 270 + 20 * p.party_index)
		p.status.clear_all()
		p.hp = p.max_hp
		p.guard_gauge = 100.0
		p._to_idle()
	for n: Node in _stage._monster_pool.active_nodes():
		_stage._monster_pool.release(n)
	var f: Player = _fighter()
	f.position = Vector2(200, 300)
	f.set_facing(1)


func _dummy(x: float, ai: bool = false) -> Monster:
	var m: Monster = _stage.spawn_monster_at(Vector2(x, 300), 100000)
	m.ai_enabled = ai
	return m


# ---------------------------------------------------------------- 가드

func _guard_setup() -> void:
	_reset_all()
	_ctx["m"] = _dummy(230)
	Input.action_press("guard")
	_wait = 3


func _guard_check() -> void:
	var f: Player = _fighter()
	Input.action_press("guard")
	var hp0: int = f.hp
	f.receive_hit({"damage": 20, "element": "physical", "from_x": 230.0, "knockback": 0.0, "stagger": 20, "attacker": _ctx["m"]})
	_ok(f.state == Player.State.GUARD and f.hp == hp0 and f.guard_gauge < 100.0,
			"가드: 앞에서 온 공격 막음 (상태 %s, HP 변화 %d, 게이지 %.0f)" % [Player.State.keys()[f.state], hp0 - f.hp, f.guard_gauge])
	var hp1: int = f.hp
	f.receive_hit({"damage": 20, "element": "physical", "from_x": 150.0, "knockback": 0.0, "stagger": 20, "attacker": _ctx["m"]})
	_ok(f.hp < hp1, "가드: 뒤에서 온 공격은 못 막음 (HP -%d)" % (hp1 - f.hp))
	_wait = 2


func _break_setup() -> void:
	_reset_all()
	Input.action_press("guard")
	_wait = 3


func _break_check() -> void:
	var f: Player = _fighter()
	Input.action_press("guard")
	for i: int in 10:
		if f.state != Player.State.GUARD:
			break
		f.receive_hit({"damage": 15, "element": "physical", "from_x": 230.0, "knockback": 0.0, "stagger": 20})
	_ok(f.state == Player.State.LOCKED and f.status.has("stun"), "가드 파괴: 게이지 0이면 기절 (상태 %s)" % Player.State.keys()[f.state])
	_wait = 2


# ---------------------------------------------------------------- 잡기·던지기

func _grab_setup() -> void:
	_reset_all()
	var m: Monster = _dummy(216)
	m.receive_hit({"damage": 1, "from_x": 200.0, "knockback": 0.0, "stagger": 20})   # 경직 상태로
	_ctx["m"] = m
	_ctx["other"] = _dummy(320)
	_wait = 1


func _grab_press() -> void:
	Input.action_press("move_right")
	_wait = 2


func _grab_throw() -> void:
	var f: Player = _fighter()
	_ok(f.state == Player.State.GRAB and f.grabbed == _ctx["m"], "잡기: 경직된 적 쪽으로 걸어가면 잡음 (상태 %s)" % Player.State.keys()[f.state])
	_ctx["other_hp"] = (_ctx["other"] as Monster).hp
	_ctx["m_hp"] = (_ctx["m"] as Monster).hp
	Input.action_press("move_right")
	Input.action_press("attack_light")
	_wait = 90


func _grab_check() -> void:
	var m: Monster = _ctx["m"]
	var other: Monster = _ctx["other"]
	_ok(m.hp < int(_ctx["m_hp"]) and other.hp < int(_ctx["other_hp"]),
			"던지기: 던진 적 피해 %d, 부딪힌 적 피해 %d" % [int(_ctx["m_hp"]) - m.hp, int(_ctx["other_hp"]) - other.hp])


# ---------------------------------------------------------------- 대시 공격

func _key(code: Key, down: bool) -> void:
	# 실제 키 입력과 같은 경로 (action_press는 '방금 눌림'이 한 프레임 늦게 잡혀서 두 번 누르기를 못 봄)
	var e: InputEventKey = InputEventKey.new()
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _dash_setup() -> void:
	_reset_all()
	_fighter().position = Vector2(150, 300)
	_ctx["m"] = _dummy(320)
	_ctx["ran"] = false
	_ctx["keys"] = true
	_ctx["run_frames"] = 0
	_key(KEY_RIGHT, true)
	_wait = 2


func _dash_tap2() -> void:
	_key(KEY_RIGHT, false)
	_wait = 2


func _dash_attack() -> void:
	_key(KEY_RIGHT, true)   # 다시 누름 → 달리기
	_wait = 3


func _dash_check() -> void:
	var f: Player = _fighter()
	_ctx["ran"] = f.state == Player.State.RUN
	_ok(bool(_ctx["ran"]), "달리기: 같은 방향 두 번 누르면 달림 (상태 %s)" % Player.State.keys()[f.state])
	_steps.insert(_step + 1, _dash_run)


func _dash_run() -> void:
	var f: Player = _fighter()
	var m: Monster = _ctx["m"]
	_ctx["run_frames"] = int(_ctx["run_frames"]) + 1
	if absf(m.position.x - f.position.x) < 44.0 or f.position.x > 300.0 or int(_ctx["run_frames"]) > 120:
		_key(KEY_A, true)
		_wait = 2   # 키 이벤트는 다음 프레임에 처리됨
		_steps.insert(_step + 1, func() -> void:
			_key(KEY_A, false)
			_ctx["dash_anim"] = f._sprite.animation
			_wait = 40)
		_steps.insert(_step + 2, func() -> void:
			_key(KEY_RIGHT, false)
			_ctx["keys"] = false
			_ok(_ctx.get("dash_anim", "") == "dash_attack" and m.hp < 100000,
					"대시 공격: 달리다 공격하면 대시 공격 (동작 %s, 적 피해 %d)" % [_ctx.get("dash_anim", ""), 100000 - m.hp]))
	else:
		_steps.insert(_step + 1, _dash_run)


# ---------------------------------------------------------------- 강인도

func _poise_check() -> void:
	_reset_all()
	var f: Player = _fighter()          # 중갑 강인도 30
	var mage: Player = _stage.party[1]  # 천 강인도 0
	mage.position = Vector2(200, 330)
	mage._to_idle()
	var hit: Dictionary = {"damage": 5, "element": "physical", "from_x": 230.0, "knockback": 0.0, "stagger": 20}
	f.receive_hit(hit.duplicate())
	mage.receive_hit({"damage": 5, "element": "physical", "from_x": 230.0, "knockback": 0.0, "stagger": 20})
	_ok(f.state != Player.State.HURT and mage.state == Player.State.HURT,
			"강인도: 중갑 파이터는 경직 없음(%s), 천 매직 유저는 경직(%s)" % [Player.State.keys()[f.state], Player.State.keys()[mage.state]])


# ---------------------------------------------------------------- 상태이상

func _status_setup() -> void:
	_reset_all()
	var m: Monster = _dummy(260)
	m.status.apply("burn")
	m.status.apply("freeze", 10)
	_ctx["m"] = m
	_ctx["m_hp"] = m.hp
	_wait = 70


func _status_check() -> void:
	var m: Monster = _ctx["m"]
	_ok(m.hp < int(_ctx["m_hp"]), "화상: 1초마다 최대 HP 비율 피해 (%d)" % (int(_ctx["m_hp"]) - m.hp))
	_ok(m.status.has("frozen") and m.state == Monster.State.LOCKED, "빙결 10스택: 얼어붙음 (상태 %s)" % Monster.State.keys()[m.state])


## 11-29 아군 빙결 보호: 얼어 있는 동안·풀린 뒤 status.freeze_guard_after초는 빙결이 안 쌓임 (몬스터는 그대로)
func _freeze_guard() -> void:
	var after: float = float(DataDB.get_tuning()["status"].get("freeze_guard_after", 0.0))
	var s: StatusEffects = StatusEffects.new()
	s.freeze_guard = true
	s.apply("freeze", 10)
	var frozen: bool = s.has("frozen")
	s.apply("freeze", 6)
	var during: int = s.stacks("freeze")
	s.update(float(DataDB.get_tuning()["status"].get("freeze_lock", 2.0)) + 0.05, 100)
	s.apply("freeze", 6)
	var right_after: int = s.stacks("freeze")
	s.update(after + 0.05, 100)
	s.apply("freeze", 6)
	var later: int = s.stacks("freeze")
	var m: StatusEffects = StatusEffects.new()
	m.apply("freeze", 10)
	m.apply("freeze", 6)
	_ok(after > 0.0 and frozen and during == 0 and right_after == 0 and later == 6 and m.stacks("freeze") == 6,
			"빙결 보호(아군): 얼음 %s, 얼어 있는 동안 %d, 풀린 직후 %d, %.1f초 뒤 %d / 몬스터는 얼어 있어도 %d" % [frozen, during, right_after, after, later, m.stacks("freeze")])


## 11-29 AI 동료가 적 장판 위에 서 있으면 장판 밖으로 걸어 나감 (ai.hazard_escape)
func _hazard_escape() -> void:
	_reset_all()
	var boss: Monster = _dummy(400)
	var mage: Player = _stage.party[1]
	mage.position = Vector2(120, 300)
	_stage.spawn_hazard(boss, Vector2(130, 296), {"radius": 40, "duration": 6, "tick_coef": 0.1, "status": ["freeze", 2]})
	var brain: AiBrain = AiBrain.new(mage)
	var was: bool = mage.controls_enabled
	mage.controls_enabled = true
	var out: Dictionary = brain.think(0.016)
	mage.controls_enabled = was
	var mv: Vector2 = out["move"]
	_ok(_stage.enemy_hazard_at(mage.position) != null and mv.x < 0.0 and mv.y > 0.0,
			"AI 동료 장판 피하기: 장판 가운데 반대쪽으로 (%s)" % mv)
	for n: Node in _stage._hazard_pool.active_nodes():
		_stage._hazard_pool.release(n)


# ---------------------------------------------------------------- 리더 교체

func _swap_setup() -> void:
	_reset_all()
	_stage._swap_ready_at = 0.0
	_ctx["leader"] = _stage.leader
	Input.action_press("swap_next")
	_wait = 2


func _swap_check() -> void:
	_ok(_stage.leader != _ctx["leader"], "리더 교체: Tab으로 다음 사람 (%s → %s)" % [(_ctx["leader"] as Player).class_id, _stage.leader.class_id])
	_ctx["leader"] = _stage.leader
	_wait = 2


func _swap_again() -> void:
	Input.action_press("swap_next")
	_steps.insert(_step + 1, func() -> void:
		_ok(_stage.leader == _ctx["leader"], "리더 교체 쿨타임: 3초 안에는 다시 못 바꿈"))
	_wait = 2


func _auto_swap() -> void:
	var old: Player = _stage.leader
	old.receive_hit({"damage": 99999, "element": "physical", "from_x": old.position.x + 10, "knockback": 0.0, "stagger": 20})
	_ok(old.is_dead and _stage.leader != old and not _stage.leader.is_dead, "리더가 쓰러지면 자동으로 다음 사람이 리더 (%s)" % _stage.leader.class_id)


func _wipe() -> void:
	for p: Player in _stage.allies():
		p.receive_hit({"damage": 99999, "element": "physical", "from_x": p.position.x + 10, "knockback": 0.0, "stagger": 20})
	_ok(_stage.phase == FloorStage.Phase.OVER, "모두 쓰러지면 실패 (phase %s)" % FloorStage.Phase.keys()[_stage.phase])


func _finish() -> void:
	for line: String in _results:
		print("[MechCheck] " + line)
	print("[MechCheck] 결과: %d개 중 %d개 실패" % [_results.size(), _fails])
	Engine.time_scale = 1.0
	get_tree().quit(0 if _fails == 0 else 1)
