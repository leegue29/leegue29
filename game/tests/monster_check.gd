extends Node
## 몬스터 40종 + 영주 점검: 하나씩 꺼내서 가만히 서 있는 파티원을 실제로 공격하는지,
## 특성(분열·재조립·물리 감소, 섹터 2: 슈퍼아머·방패·재생·자폭·석상·광폭)이 되는지.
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
	for i: int in range(1, 41):
		_ids.append(str(i))
	_ids.append("lord")
	_extra = [_split_check, _revive_check, _resist_check, _armor_check, _shield_check, _regen_check, _blast_check,
			_dormant_check, _berserk_check]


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
		var start_x: float = 270.0 if Monster.config_for(_current).has("dormant") else 330.0
		_monster = _stage.spawn_monster_at(Vector2(start_x, 300), 100000, _current)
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


func _report(ok: bool, text: String) -> void:
	print("[MonsterCheck] %s %s" % ["OK  " if ok else "FAIL", text])
	if not ok:
		_fails += 1


func _hit(m: Monster, dmg: int, from_x: float, stagger: float, extra: Dictionary = {}) -> void:
	var h: Dictionary = {"damage": dmg, "from_x": from_x, "knockback": 0.0, "stagger": stagger, "element": "physical"}
	h.merge(extra, true)
	m.receive_hit(h)


func _armor_check() -> void:
	_clear()
	var m: Monster = _stage.spawn_monster_at(Vector2(330, 300), 10000, "23")
	m.ai_enabled = false
	_hit(m, 10, 300.0, 20.0)
	var light_ok: bool = m.state != Monster.State.HURT
	_hit(m, 10, 300.0, 60.0)
	var heavy_ok: bool = m.state == Monster.State.HURT
	_report(light_ok and heavy_ok, "오크 전사 슈퍼아머: 약공격엔 안 움찔(%s), 강공격엔 경직(%s)" % [light_ok, heavy_ok])


func _shield_check() -> void:
	_clear()
	var m: Monster = _stage.spawn_monster_at(Vector2(330, 300), 10000, "39")
	m.ai_enabled = false
	m.set_facing(-1)
	_hit(m, 100, 300.0, 20.0)       # 앞(왼쪽)에서
	var front: int = 10000 - m.hp
	m._set_state(Monster.State.APPROACH)
	m.set_facing(-1)
	_hit(m, 100, 360.0, 20.0)       # 등 뒤(오른쪽)에서
	var back: int = 10000 - front - m.hp
	_report(front <= 20 and back == 100, "방패병: 앞 100 → %d, 등 뒤 100 → %d" % [front, back])


func _regen_check() -> void:
	_clear()
	var m: Monster = _stage.spawn_monster_at(Vector2(330, 300), 10000, "35")
	m.ai_enabled = false
	_hit(m, 5000, 300.0, 80.0)
	var after_hit: int = m.hp
	_current = "wait"
	_stage.schedule(1.5, func() -> void:
		var regen: int = m.hp - after_hit
		_hit(m, 100, 300.0, 80.0, {"element": "fire"})
		var before_fire: int = m.hp
		_stage.schedule(1.5, func() -> void:
			_report(regen > 100 and m.hp == before_fire, "트롤 재생: 1.5초에 +%d, 화염 뒤 1.5초 +%d" % [regen, m.hp - before_fire])
			_current = ""))


func _blast_check() -> void:
	_clear()
	_tank.position = Vector2(300, 300)
	_tank.invulnerable_until = 0.0
	var m: Monster = _stage.spawn_monster_at(Vector2(320, 300), 0, "30")
	m.ai_enabled = false
	var before: int = _tank.hp
	_kill(m)
	_current = "wait"
	_stage.schedule(1.2, func() -> void:
		_report(_tank.hp < before, "좀비 자폭: 쓰러진 뒤 옆 파티원 피해 %d" % (before - _tank.hp))
		_current = "")


func _dormant_check() -> void:
	_clear()
	_tank.position = Vector2(100, 300)
	var m: Monster = _stage.spawn_monster_at(Vector2(400, 300), 10000, "32")
	var still: bool = m._dormant
	_hit(m, 100, 380.0, 20.0)
	var taken: int = 10000 - m.hp
	_report(still and not m._dormant and taken < 30, "가고일 석상: 대기 %s, 맞으면 깨어남 %s, 받은 피해 100 → %d" % [still, not m._dormant, taken])


func _berserk_check() -> void:
	_clear()
	var m: Monster = _stage.spawn_monster_at(Vector2(330, 300), 1000, "24")
	m.ai_enabled = false
	var calm: float = m._tempo()
	_hit(m, 600, 300.0, 20.0)
	_report(calm == 1.0 and m._tempo() > 1.0, "오크 광전사: HP 40%%에서 속도 ×%.1f" % m._tempo())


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
