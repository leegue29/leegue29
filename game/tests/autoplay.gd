extends Node
## 자동 플레이 테스트. 봇이 리더를 조작하고(입력 액션을 눌러서), 나머지 4명은 AI 동료로 층을 깬다.
## 실행 (game 폴더에서, 빨리 감기):
##   godot --headless --path . --fixed-fps 60 res://tests/autoplay.tscn                    (1층)
##   godot --headless --path . --fixed-fps 60 res://tests/autoplay.tscn -- --floors=1-20    (여러 층)
##   창 모드 + -- --shots=폴더 면 화면도 캡처
##   -- --level=20 --grade=B : 테스트 파티 레벨·등급 (없으면 tuning의 party.fallback_level·fallback_grade)
## 통과 조건: 모든 층을 시간 안에 클리어.

const TIME_LIMIT: float = 300.0

var _floors: Array[int] = [1]
var _index: int = 0
var _stage: FloorStage
var _time: float = 0.0
var _attack_tick: int = 0
var _last_phase: int = -1
var _kills: int = 0
var _max_counts: Dictionary = {}
var _results: Array[String] = []
var _fails: int = 0
var _hitstop_seen: bool = false
var _shot_dir: String = "-"
var _shot_next: float = 3.0
var _shot_phase: int = -1
var _boss_phase_max: int = 0
var _level: int = 0
var _grade: String = ""


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--floors="):
			var spec: PackedStringArray = arg.trim_prefix("--floors=").split("-")
			var a: int = int(spec[0])
			var b: int = int(spec[spec.size() - 1])
			_floors = []
			for f: int in range(a, b + 1):
				_floors.append(f)
		elif arg.begins_with("--level="):
			_level = int(arg.trim_prefix("--level="))
		elif arg.begins_with("--grade="):
			_grade = arg.trim_prefix("--grade=")
		elif arg.begins_with("--shots=") and DisplayServer.get_name() != "headless":
			_shot_dir = arg.trim_prefix("--shots=")
	_start_floor()


func _start_floor() -> void:
	if _stage != null:
		_stage.queue_free()
		_stage = null
	Engine.time_scale = 1.0
	_time = 0.0
	_kills = 0
	_last_phase = -1
	_max_counts = {}
	_boss_phase_max = 0
	_shot_next = 3.0
	_shot_phase = -1
	GameState.current_floor = _floors[_index]
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = _floors[_index]
	_stage.fallback_level_override = _level
	_stage.fallback_grade_override = _grade
	add_child(_stage)
	for m: Node in _stage._monster_pool._free:
		(m as Monster).died.connect(func(_a: BeltActor) -> void: _kills += 1)


func _process(_delta: float) -> void:
	if Engine.time_scale < 1.0:
		_hitstop_seen = true   # 히트스톱 중에는 물리 프레임이 거의 안 돌아서 여기서 확인
	if _stage != null and _shot_dir != "-":
		if _time >= _shot_next or _stage.phase != _shot_phase:
			_shot_phase = _stage.phase
			_shot_next = _time + 1.7
			get_viewport().get_texture().get_image().save_png("%s/f%02d_t%05.1f_%s.png" % [
				_shot_dir, _stage.floor_num, _time, FloorStage.Phase.keys()[_stage.phase]])


func _physics_process(_delta: float) -> void:
	if _stage == null or _stage.leader == null:
		return
	_time += 1.0 / 60.0
	var counts: Dictionary = _stage.active_counts()
	for k: String in counts:
		_max_counts[k] = maxi(int(_max_counts.get(k, 0)), int(counts[k]))
	if _stage.boss != null:
		_boss_phase_max = maxi(_boss_phase_max, _stage.boss.phase + 1)
	if _stage.phase != _last_phase:
		_last_phase = _stage.phase
	match _stage.phase:
		FloorStage.Phase.CLEAR:
			_next(true, "클리어")
			return
		FloorStage.Phase.OVER:
			_next(false, "전멸")
			return
	if _time > TIME_LIMIT:
		_next(false, "시간 초과")
		return
	# 오래 끌면 남은 적을 찍어 둠 (못 잡는 적 찾기용)
	if int(_time * 60.0) % 1200 == 0 and _time > 60.0:
		var left: Array[String] = []
		for n: Node in _stage._monster_pool.active_nodes():
			var m: Monster = n as Monster
			left.append("#%s %s (%.0f,%.0f) HP %d/%d" % [m.monster_id, Monster.State.keys()[m.state], m.position.x, m.position.y, m.hp, m.max_hp])
		if not left.is_empty():
			print("[Autoplay] %.0f초 남은 적: %s, 카메라 %.0f, 리더 (%.0f,%.0f)" % [_time, ", ".join(left), _stage._camera.position.x,
				_stage.leader.position.x, _stage.leader.position.y])
	_drive(_stage.leader)


func _release_all() -> void:
	for a: String in ["move_left", "move_right", "move_up", "move_down", "attack_light", "attack_heavy", "jump", "dodge",
			"skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]:
		Input.action_release(a)


func _drive(p: Player) -> void:
	_release_all()
	var target: Monster = _stage.nearest_enemy(p.position, 9999.0) as Monster
	if target == null:
		if _stage.phase == FloorStage.Phase.GO:
			Input.action_press("move_right")
		return
	_attack_tick += 1
	# 보스가 예고 중이면 위아래로 비켜 섬
	if target.is_boss and target.state == Monster.State.WINDUP and absf(target.position.x - p.position.x) < 260.0:
		Input.action_press("move_up" if p.position.y > (_stage.band.x + _stage.band.y) / 2.0 else "move_down")
		return
	var reach: float = 60.0 if target.is_boss else 28.0
	var side: float = -1.0 if target.position.x > p.position.x else 1.0
	var goal: Vector2 = target.position + Vector2(reach * side, 0)
	var diff: Vector2 = goal - p.position
	var close: bool = absf(target.position.x - p.position.x) < reach + 14.0 and absf(target.position.y - p.position.y) < 6.0
	if close:
		if (p.facing > 0) != (target.position.x > p.position.x):
			Input.action_press("move_right" if target.position.x > p.position.x else "move_left")
		elif p.can_use_skill("ultimate") and (_stage.enemies_in_circle(p.position, 120.0).size() >= 2 or target.is_boss):
			Input.action_press("ultimate")
		elif _attack_tick % 45 == 0:
			var slot: String = ["skill_1", "skill_2", "skill_3", "skill_4"].pick_random()
			if p.can_use_skill(slot):
				Input.action_press(slot)
		elif target.state == Monster.State.WINDUP and p.state in [Player.State.IDLE, Player.State.MOVE] and randf() < 0.4:
			Input.action_press("dodge")
		elif _attack_tick % 6 == 0:
			Input.action_press("attack_heavy" if _attack_tick % 90 == 0 else "attack_light")
	else:
		if diff.x < -4.0:
			Input.action_press("move_left")
		elif diff.x > 4.0:
			Input.action_press("move_right")
		if diff.y < -3.0:
			Input.action_press("move_up")
		elif diff.y > 3.0:
			Input.action_press("move_down")


func _next(ok: bool, why: String) -> void:
	var alive: int = _stage.allies().size()
	var dmg: Array[String] = []
	for m: Player in _stage.party:
		dmg.append("%s %d" % [m.class_id, m.damage_dealt])
	var line: String = "%s %2d층 %-13s %s %.1fs 처치 %d 생존 %d/%d%s 최대동시 %s | 피해 %s" % [
		"OK  " if ok else "FAIL", _stage.floor_num, _stage.plan["type"], why, _time, _kills, alive, _stage.party.size(),
		(" 보스페이즈 %d" % _boss_phase_max) if _stage.boss != null else "", str(_max_counts), ", ".join(dmg)]
	print("[Autoplay] " + line)
	_results.append(line)
	if not ok:
		_fails += 1
	_index += 1
	if _index >= _floors.size():
		print("[Autoplay] 결과: %d층 중 %d층 실패, 히트스톱 %s" % [_floors.size(), _fails, "있음" if _hitstop_seen else "없음"])
		_release_all()
		Engine.time_scale = 1.0
		get_tree().quit(0 if _fails == 0 else 1)
		return
	_start_floor()
