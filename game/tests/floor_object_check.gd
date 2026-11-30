extends Node
## 층 전용 오브젝트 점검 (기획서 5-2 섹터 1, 5-3 섹터 2): 2층 불타는 수레, 8층 실종 주민의 흔적, 11층 독 웅덩이, 12층 함정(씨프 보너스), 28층 눈더미 기습, 36층 독침 둥지·창고 상자.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/floor_object_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves/).

var _fails: int = 0
var _stage: FloorStage


func _ok(cond: bool, text: String) -> void:
	print("[FloorObjectCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	await _cart()
	await _trace()
	await _pool()
	await _traps()
	await _snow()
	await _nest()
	GameState.profile = {}
	print("[FloorObjectCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _make(floor_num: int) -> FloorStage:
	if _stage != null:
		_stage.free()
	GameState.current_floor = floor_num
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = floor_num
	_stage.auto_waves = false
	add_child(_stage)
	for p: Player in _stage.party:
		p.controls_enabled = false   # 가만히 세워 두고 오브젝트만 확인
	return _stage


func _wait(frames: int) -> void:
	for i: int in frames:
		await get_tree().physics_frame


func _fight_zones(st: FloorStage) -> int:
	var n: int = 0
	for z: Dictionary in st._zones:
		if not z["boss"]:
			n += 1
	return n


func _of(st: FloorStage, kind: String) -> Array:
	var out: Array = []
	for o: FloorObject in st.floor_objects:
		if o.kind == kind:
			out.append(o)
	return out


func _cart() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var st: FloorStage = _make(2)
	var carts: Array = []
	for b: Breakable in st.breakables:
		if b.kind == "cart":
			carts.append(b)
	_ok(carts.size() == _fight_zones(st), "2층 전투 구역마다 불타는 수레 (%d개)" % carts.size())
	var cart: Breakable = carts[0]
	var p: Player = st.party[1]
	p.position = cart.position + Vector2(20, 0)
	var m: Monster = st.spawn_monster_at(cart.position + Vector2(-20, 0), 100000)
	await _wait(80)
	_ok(p.status.has("burn") and m.status.has("burn"), "수레 곁의 아군·적 모두 화상")
	var gold: int = int(GameState.profile["gold"])
	for i: int in int(cart.cfg["hits"]):
		st.deal_hit(st.leader, cart, {"coef": 1.0})
	var want: int = int(cart.cfg["gold_base"]) + int(cart.cfg["gold_per_floor"]) * 2
	_ok(cart.is_dead and int(GameState.profile["gold"]) == gold + want, "%d번 쳐서 부숨 → 금화 %d" % [int(cart.cfg["hits"]), want])
	p.status.clear_all()
	await _wait(80)
	_ok(not p.status.has("burn"), "부순 수레는 더 이상 안 태움")
	_ok("cart" in DataDB.get_tuning()["ai"]["break_kinds"], "AI 동료도 적이 없으면 수레를 부숨 (break_kinds)")


func _trace() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var st: FloorStage = _make(8)
	var tr_list: Array = _of(st, "trace")
	_ok(tr_list.size() == 1 and (tr_list[0] as FloorObject).armed, "8층 실종 주민의 흔적 1개")
	st.leader.position = (tr_list[0] as FloorObject).position + Vector2(10, 0)
	await _wait(10)
	_ok(not (tr_list[0] as FloorObject).armed and GameState.get_flag("trace_f8") == "found", "리더가 다가가면 이야기 + 플래그")
	st = _make(8)
	_ok(not (_of(st, "trace")[0] as FloorObject).armed, "다시 오면 이미 읽은 흔적 (반짝이지 않음)")


func _pool() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var st: FloorStage = _make(11)
	var pools: Array = _of(st, "poison_pool")
	_ok(pools.size() == 2 * _fight_zones(st), "11층 독 웅덩이 구역마다 2개 (%d개)" % pools.size())
	var p: Player = st.party[1]
	p.position = (pools[0] as FloorObject).position
	await _wait(300)
	var cap: int = int((pools[0] as FloorObject).cfg["stack_cap"])
	_ok(p.status.has("poison") and p.status.stacks("poison") <= cap, "웅덩이에 서 있으면 독 (5초 뒤 %d중첩, 최대 %d)" % [p.status.stacks("poison"), cap])
	var q: Player = st.leader
	q.position = (pools[0] as FloorObject).position + Vector2(0, -60)
	q.status.clear_all()
	await _wait(120)
	_ok(not q.status.has("poison"), "웅덩이 밖은 괜찮음")


func _traps() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")   # 파티: 파이터 + 견습 검사 (씨프 없음)
	var st: FloorStage = _make(12)
	var traps: Array = _of(st, "trap")
	_ok(traps.size() == 3 * _fight_zones(st), "12층 함정 구역마다 3개 (%d개)" % traps.size())
	var armed: bool = true
	for o: FloorObject in traps:
		armed = armed and o.armed
	_ok(armed, "씨프가 없으면 함정이 살아 있음")
	var p: Player = st.party[1]
	var t: FloorObject = traps[0]
	for cand: FloorObject in traps:   # 다른 함정이 곁에 없는 것 (자리가 무작위라 붙어 있을 수 있음)
		var alone: bool = true
		for other: FloorObject in traps:
			if other != cand and other.position.distance_to(cand.position) < 40.0:
				alone = false
		if alone:
			t = cand
			break
	p.position = t.position
	await _wait(10)
	var hit: int = p.max_hp - p.hp
	_ok(not t.armed and hit == roundi(float(p.max_hp) * float(t.cfg["damage"])), "밟으면 최대 HP %.0f%% 피해 (%d)" % [float(t.cfg["damage"]) * 100.0, hit])
	p.hp = p.max_hp
	p.invulnerable_until = 0.0
	await _wait(30)
	_ok(p.hp == p.max_hp, "한 번 터진 함정은 다시 안 터짐 (HP %d/%d, 상태 %s)" % [p.hp, p.max_hp, str(p.status.list())])
	# 씨프가 있으면 층 시작 때 모두 해체 + 금화
	GameState.new_profile(GameState.Difficulty.NORMAL, "thief")
	var gold: int = int(GameState.profile["gold"])
	st = _make(12)
	traps = _of(st, "trap")
	var any_armed: bool = false
	for o: FloorObject in traps:
		any_armed = any_armed or o.armed
	var want: int = traps.size() * int((traps[0] as FloorObject).cfg["thief_gold"])
	_ok(not any_armed and int(GameState.profile["gold"]) == gold + want, "씨프가 있으면 함정 %d개 해체 + 금화 %d" % [traps.size(), want])


func _kind(st: FloorStage, kind: String) -> Array:
	var out: Array = []
	for b: Breakable in st.breakables:
		if b.kind == kind:
			out.append(b)
	return out


func _monsters(st: FloorStage, id: String) -> int:
	var n: int = 0
	for m: Node in st._monster_pool.active_nodes():
		if (m as Monster).monster_id == id and not (m as Monster).is_dead:
			n += 1
	return n


## 파티를 화면 왼쪽 끝으로 (오브젝트에서 멀리)
func _park(st: FloorStage) -> void:
	for p: Player in st.party:
		p.position = Vector2(st.screen_x_range().x + 4.0, p.position.y)


## 화면 안(0구역)의 첫 번째 것 (층에 막 들어오면 카메라가 아직 안 잡혀 있어 몇 프레임 기다림)
func _first_on_screen(st: FloorStage, list: Array) -> Breakable:
	await _wait(5)
	var xr: Vector2 = st.screen_x_range()
	for b: Breakable in list:
		if b.position.x > xr.x + 60.0 and b.position.x < xr.y:
			return b
	return null


func _snow() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var st: FloorStage = _make(28)
	var mounds: Array = _kind(st, "snow_mound")
	_ok(mounds.size() == 2 * _fight_zones(st), "28층 눈더미 구역마다 2개 (%d개)" % mounds.size())
	_park(st)
	var b: Breakable = await _first_on_screen(st, mounds)
	_ok(b != null and not b.is_dead and _monsters(st, "28") == 0, "멀리 있으면 아무 일 없음")
	st.party[1].position = b.position + Vector2(10, 0)
	await _wait(10)
	_ok(b.is_dead and _monsters(st, "28") == int(b.extra["ambush_count"]), "아군이 다가가면 프로스트 고블린 %d마리가 튀어나옴" % _monsters(st, "28"))
	# 먼저 부수면 기습 없이 금화
	st = _make(28)
	_park(st)
	b = await _first_on_screen(st, _kind(st, "snow_mound"))
	var gold: int = int(GameState.profile["gold"])
	for i: int in int(b.cfg["hits"]):
		st.deal_hit(st.leader, b, {"coef": 1.0})
	await _wait(10)
	var want: int = int(b.cfg["gold_base"]) + int(b.cfg["gold_per_floor"]) * 28
	_ok(b.is_dead and int(GameState.profile["gold"]) == gold + want and _monsters(st, "28") == 0,
			"%d번 쳐서 먼저 부수면 기습 없음 + 금화 %d" % [int(b.cfg["hits"]), want])


func _nest() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var st: FloorStage = _make(36)
	var nests: Array = _kind(st, "nest")
	_ok(nests.size() == _fight_zones(st), "36층 독침 둥지 구역마다 1개 (%d개)" % nests.size())
	_ok(_kind(st, "crate").size() >= 2 * _fight_zones(st) and _kind(st, "crate_iron").size() >= _fight_zones(st),
			"창고 상자: 구역마다 나무 상자 2개 + 철테 상자 1개 이상 (%d·%d개)" % [_kind(st, "crate").size(), _kind(st, "crate_iron").size()])
	_park(st)
	var b: Breakable = await _first_on_screen(st, nests)
	await _wait(int((float(b.extra["first_delay"]) + 0.5) * 60.0))
	_ok(b.spawned == 1 and _monsters(st, "36") >= 1, "%.0f초 뒤 스콜피온이 기어 나옴" % float(b.extra["first_delay"]))
	var cap: int = int(b.extra["max_spawns"])
	for i: int in cap + 1:   # 간격을 기다리지 않고 바로 다음 차례로
		b.next_at = st._game_time
		await _wait(8)
	_ok(b.spawned == cap, "최대 %d마리까지만 (%d)" % [cap, b.spawned])
	# 부수면 금화 + 멈춤
	st = _make(36)
	_park(st)
	b = await _first_on_screen(st, _kind(st, "nest"))
	var gold: int = int(GameState.profile["gold"])
	for i: int in int(b.cfg["hits"]):
		st.deal_hit(st.leader, b, {"coef": 1.0})
	b.next_at = st._game_time
	await _wait(10)
	var want: int = int(b.cfg["gold_base"]) + int(b.cfg["gold_per_floor"]) * 36
	_ok(b.is_dead and b.spawned == 0 and int(GameState.profile["gold"]) == gold + want, "%d번 쳐서 부수면 멈춤 + 금화 %d" % [int(b.cfg["hits"]), want])
	_ok(Array(DataDB.get_tuning()["ai"]["break_kinds"]).find("nest") == 0, "AI 동료는 적이 없으면 둥지부터 부숨 (break_kinds 맨 앞)")
	_stage.free()
	_stage = null
