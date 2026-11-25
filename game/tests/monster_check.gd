extends Node
## 몬스터 20종 점검: 하나씩 꺼내서 가만히 서 있는 파티원을 실제로 공격하는지, 특성(분열·재조립·물리 감소)이 되는지.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/monster_check.tscn

const WAIT_FRAMES: int = 420
const TANK_HP: int = 1000000

var _stage: FloorStage
var _tank: Player
var _ids: Array[String] = []
var _current: String = ""
var _monster: Monster
var _frames: int = 0
var _hp_before: int = 0
var _fails: int = 0
var _extra: Array = []


func _ready() -> void:
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.auto_waves = false
	_stage.floor_override = 20
	_stage.roster_override = ["dwarf"]
	add_child(_stage)
	_tank = _stage.party[0]
	_tank.controls_enabled = false
	for i: int in range(1, 21):
		_ids.append(str(i))
	_extra = [_split_check, _revive_check, _resist_check]


func _physics_process(_delta: float) -> void:
	if _current == "wait":
		return
	if _current == "":
		if _ids.is_empty():
			if _extra.is_empty():
				print("[MonsterCheck] 결과: 실패 %d개" % _fails)
				get_tree().quit(0 if _fails == 0 else 1)
				return
			(_extra.pop_front() as Callable).call()
			return
		_current = _ids.pop_front()
		_clear()
		_tank.max_hp = TANK_HP
		_tank.hp = TANK_HP
		_tank.position = Vector2(200, 300)
		_tank.status.clear_all()
		_tank._to_idle()
		_monster = _stage.spawn_monster_at(Vector2(330, 300), 100000, _current)
		_hp_before = _tank.hp
		_frames = 0
		return
	_frames += 1
	_tank.invulnerable_until = 0.0
	if _tank.hp < _hp_before or _frames >= WAIT_FRAMES:
		var cfg: Dictionary = Monster.config_for(_current)
		var ok: bool = _tank.hp < _hp_before
		print("[MonsterCheck] %s #%-2s %-8s %-14s 공격까지 %.1f초 피해 %d 상태 %s" % [
			"OK  " if ok else "FAIL", _current, cfg.get("kind", "melee"), cfg.get("_name", ""), _frames / 60.0,
			_hp_before - _tank.hp, ",".join(_tank.status.list())])
		if not ok:
			_fails += 1
		_current = ""


func _clear() -> void:
	# 앞 몬스터가 남긴 장판·투사체까지 모두 치움
	for pool: ObjectPool in [_stage._monster_pool, _stage._hazard_pool, _stage._projectile_pool]:
		for n: Node in pool.active_nodes():
			pool.release(n)


func _kill(m: Monster) -> void:
	m.receive_hit({"damage": m.hp * 2 + 10, "from_x": m.position.x - 10.0, "knockback": 0.0, "stagger": 20, "element": "physical"})


func _split_check() -> void:
	_clear()
	var m: Monster = _stage.spawn_monster_at(Vector2(330, 300), 0, "8")
	m.ai_enabled = false
	_kill(m)
	_stage.schedule(1.2, func() -> void:
		var n: int = _stage._monster_pool.active_count()
		var ok: bool = n == 2
		print("[MonsterCheck] %s 슬라임 분열: 죽은 뒤 작은 슬라임 %d마리" % ["OK  " if ok else "FAIL", n])
		if not ok:
			_fails += 1)
	_current = "wait"
	_stage.schedule(1.3, func() -> void: _current = "")


func _revive_check() -> void:
	_clear()
	var m: Monster = _stage.spawn_monster_at(Vector2(330, 300), 0, "14")
	m.ai_enabled = false
	_kill(m)
	var down_ok: bool = not m.is_dead
	_stage.schedule(2.5, func() -> void:
		var ok: bool = down_ok and not m.is_dead and m.hp > 1 and m.state != Monster.State.DOWN
		print("[MonsterCheck] %s 해골 재조립: 쓰러진 뒤 다시 일어남 (HP %d, 상태 %s)" % ["OK  " if ok else "FAIL", m.hp, Monster.State.keys()[m.state]])
		if not ok:
			_fails += 1
		# 신성으로 쓰러뜨리면 재조립 안 함
		var m2: Monster = _stage.spawn_monster_at(Vector2(380, 300), 0, "14")
		m2.ai_enabled = false
		m2.receive_hit({"damage": m2.hp + 10, "from_x": 370.0, "knockback": 0.0, "stagger": 20, "element": "holy"})
		var ok2: bool = m2.is_dead
		print("[MonsterCheck] %s 해골: 신성으로 쓰러뜨리면 재조립 안 함" % ("OK  " if ok2 else "FAIL"))
		if not ok2:
			_fails += 1)
	_current = "wait"
	_stage.schedule(2.7, func() -> void: _current = "")


func _resist_check() -> void:
	_clear()
	var m: Monster = _stage.spawn_monster_at(Vector2(330, 300), 10000, "8")
	m.ai_enabled = false
	var hit: Dictionary = {"damage": 100, "from_x": 300.0, "knockback": 0.0, "stagger": 20, "element": "physical"}
	m.receive_hit(hit)
	var ok: bool = 10000 - m.hp == 70
	print("[MonsterCheck] %s 슬라임 물리 피해 -30%% (100 → %d)" % ["OK  " if ok else "FAIL", 10000 - m.hp])
	if not ok:
		_fails += 1
