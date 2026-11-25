extends Node
## 섹터 2 점검 (7단계): 33층 분기 선택 → 저장 플래그, 39층 크라이오스가 '영주를 믿었을 때만' 영주를 부름,
## 층 기믹(24층 빙판, 26층 눈사태, 32층 고드름, 37층 강풍, 22층 눈보라 화면).
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/sector2_check.tscn
## 실제 저장은 건드리지 않음 (user://test_saves/).

var _fails: int = 0
var _steps: Array[Callable] = []
var _stage: FloorStage
var _wait: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[Sector2Check] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_steps = [_branch_check, _lord_check, _gimmick_slippery, _gimmick_avalanche, _gimmick_icicles, _gimmick_wind, _gimmick_blizzard]
	_next()


func _next() -> void:
	if _stage != null:
		_stage.queue_free()
		_stage = null
	if _steps.is_empty():
		print("[Sector2Check] 결과: 실패 %d개" % _fails)
		get_tree().quit(0 if _fails == 0 else 1)
		return
	(_steps.pop_front() as Callable).call_deferred()


func _make_stage(floor_num: int, waves: bool = false) -> FloorStage:
	GameState.current_floor = floor_num
	var st: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	st.floor_override = floor_num
	st.auto_waves = waves
	add_child(st)
	return st


func _branch_check() -> void:
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	_ok(GameState.get_flag("lord_choice") == "survivors", "선택 전 기본값 = 생존자 편")
	_stage = _make_stage(33)
	_ok(not _stage.plan["branch"].is_empty(), "33층 설계도에 분기 설정이 있음")
	_stage._show_rewards()
	var cs: CardScreen = _stage._card_screen
	_ok(cs._root.visible and cs._cards.is_empty(), "33층 클리어 → 카드보다 먼저 선택지가 뜸")
	_stage._on_menu_chosen("branch_trust")
	_ok(GameState.get_flag("lord_choice") == "trust", "영주를 믿음 → 플래그 trust")
	_ok(not cs._cards.is_empty(), "선택한 뒤 카드 보상으로 넘어감")
	_ok(GameState.is_cleared(33), "33층 클리어 기록")
	_next()


## 크라이오스 2페이즈 패턴을 여러 번 골라서 영주 소환이 나오는지
func _lord_picks() -> int:
	var b: Boss = _stage.boss
	b.phase = 1
	var n: int = 0
	for i: int in 200:
		b._pattern_cd.clear()
		b._pick_pattern()
		if String(b._pattern.get("monster", "")) == "lord":
			n += 1
	return n


func _lord_check() -> void:
	_stage = _make_stage(39)
	_stage.boss.spawn_boss("cryos", Vector2(400, 300), 39)
	var trust: int = _lord_picks()
	GameState.set_flag("lord_choice", "survivors")
	var surv: int = _lord_picks()
	_ok(trust > 0 and surv == 0, "크라이오스 2페이즈 영주 소환: 믿음 %d번, 생존자 편 %d번 (200번 중)" % [trust, surv])
	_stage.summon_monsters(_stage.boss, "lord", 1)
	var lord: Monster = null
	for n: Node in _stage._monster_pool.active_nodes():
		if (n as Monster).monster_id == "lord":
			lord = n
	_ok(lord != null and lord.max_hp > 0 and lord.element == "ice", "배신한 영주가 소환됨 (HP %d)" % (lord.max_hp if lord else 0))
	_next()


func _gimmick_slippery() -> void:
	_stage = _make_stage(24)
	_ok(_stage.ground_accel > 0.0, "24층 얼음 다리: 미끄러운 바닥 (가속 %.0f)" % _stage.ground_accel)
	var st2: FloorStage = _stage
	_stage = null
	st2.queue_free()
	var normal: FloorStage = _make_stage(23)
	_ok(normal.ground_accel == 0.0, "23층은 보통 바닥")
	_stage = normal
	_next()


## 기믹 타이머를 당겨서 바로 발동시키고, 파티원이 피해를 받는지 봄
func _fire_gimmick(floor_num: int, frames: int, check: Callable) -> void:
	_stage = _make_stage(floor_num)
	_stage.phase = FloorStage.Phase.FIGHT
	for p: Player in _stage.party:
		p.controls_enabled = false
		p.max_hp = 100000
		p.hp = 100000
		p.position.y = _stage.party[0].position.y
	_stage._gimmick_timer = 0.0
	_wait = frames
	set_meta("check", check)


func _physics_process(_delta: float) -> void:
	if _wait <= 0 or _stage == null:
		return
	_stage.phase = FloorStage.Phase.FIGHT
	for p: Player in _stage.party:
		p.invulnerable_until = 0.0
	_wait -= 1
	if _wait == 0:
		(get_meta("check") as Callable).call()
		_next()


func _gimmick_avalanche() -> void:
	_fire_gimmick(26, 120, func() -> void:
		var hurt: int = 0
		for p: Player in _stage.party:
			if p.hp < 100000:
				hurt += 1
		_ok(hurt > 0, "26층 눈사태: 같은 줄에 선 파티원 %d명 피해" % hurt))


func _gimmick_icicles() -> void:
	_fire_gimmick(32, 90, func() -> void:
		var hurt: int = 0
		for p: Player in _stage.party:
			if p.hp < 100000:
				hurt += 1
		_ok(hurt > 0, "32층 고드름: 파티원 %d명 피해" % hurt))


func _gimmick_wind() -> void:
	_fire_gimmick(37, 90, func() -> void:
		_ok(_stage._wind_left > 0.0 and absf(_stage._wind_dir) == 1.0, "37층 강풍: 바람이 붊 (방향 %+.0f, 남은 %.1f초)" % [_stage._wind_dir, _stage._wind_left]))


func _gimmick_blizzard() -> void:
	_stage = _make_stage(22)
	_ok(_stage._weather != null and _stage._weather.fog > 0.0, "22층 눈보라: 시야 제한 화면")
	var st21: FloorStage = _stage
	_stage = null
	st21.queue_free()
	_stage = _make_stage(5)
	_ok(_stage._weather == null, "섹터 1에는 눈 화면 없음")
	_next()
