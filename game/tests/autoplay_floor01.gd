extends Node
## 1층 자동 플레이 테스트. 입력 액션을 눌러서 봇이 직접 싸우고, 결과를 출력한다.
## 실행 (game 폴더에서, 빨리 감기):
##   godot --headless --path . --fixed-fps 60 res://tests/autoplay_floor01.tscn
## 통과 조건: 층 클리어까지 가고, 에러가 없을 것.

const TIME_LIMIT: float = 240.0

var _stage: FloorStage
var _time: float = 0.0
var _attack_tick: int = 0
var _last_phase: int = -1
var _kills: int = 0
var _hits_landed: int = 0
var _hits_taken: int = 0
var _max_combo: int = 0
var _anims_seen: Dictionary = {}
var _hitstop_seen: bool = false
var _dodges: int = 0
var _jumps: int = 0
var _skills_used: int = 0


func _ready() -> void:
	_stage = (load("res://scenes/stages/floor_01.tscn") as PackedScene).instantiate() as FloorStage
	add_child(_stage)
	_wrap_stage_signals()


var _shot_dir: String = ""
var _shot_next: float = 3.0
var _shot_phase: int = -1


func _process(_delta: float) -> void:
	if Engine.time_scale < 1.0:
		_hitstop_seen = true   # 히트스톱 중에는 물리 프레임이 거의 안 돌아서 여기서 확인
	_take_shots()


## 화면 캡처 (창 모드에서만): godot --path . res://tests/autoplay_floor01.tscn -- --shots=폴더
func _take_shots() -> void:
	if _shot_dir == "":
		for arg: String in OS.get_cmdline_user_args():
			if arg.begins_with("--shots="):
				_shot_dir = arg.trim_prefix("--shots=")
		if _shot_dir == "":
			_shot_dir = "-"
	if _shot_dir == "-" or DisplayServer.get_name() == "headless":
		return
	var phase_changed: bool = _stage.phase != _shot_phase
	if _time >= _shot_next or phase_changed:
		_shot_phase = _stage.phase
		_shot_next = _time + 2.5
		var img: Image = get_viewport().get_texture().get_image()
		img.save_png("%s/t%05.1f_%s.png" % [_shot_dir, _time, FloorStage.Phase.keys()[_stage.phase]])


func _physics_process(_delta: float) -> void:
	_time += 1.0 / 60.0
	var p: Player = _stage.leader
	_anims_seen[p._sprite.animation] = true
	_max_combo = maxi(_max_combo, p._combo_index)
	if _stage.phase != _last_phase:
		_last_phase = _stage.phase
		print("[Test] t=%.1fs phase=%s HP=%d/%d" % [_time, FloorStage.Phase.keys()[_stage.phase], p.hp, p.max_hp])
	match _stage.phase:
		FloorStage.Phase.CLEAR:
			_finish(true, "층 클리어")
			return
		FloorStage.Phase.OVER:
			_finish(false, "플레이어 쓰러짐")
			return
	if _time > TIME_LIMIT:
		_finish(false, "시간 초과")
		return
	_drive(p)


func _wrap_stage_signals() -> void:
	# 피해 숫자를 보여 주는 함수가 불릴 때 같이 셈
	for m: Node in _stage._monster_pool._free:
		(m as Monster).died.connect(func(_a: BeltActor) -> void: _kills += 1)
	for member: Player in _stage.party:
		member.hp_changed.connect(func(_hp: int, _m: int) -> void: _hits_taken += 1)


func _release_all() -> void:
	for a: String in ["move_left", "move_right", "move_up", "move_down", "attack_light", "attack_heavy", "jump", "dodge",
			"skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]:
		Input.action_release(a)


func _drive(p: Player) -> void:
	_release_all()
	var monsters: Array[Node] = _stage._monster_pool.active_nodes()
	var target: Monster = null
	var best: float = INF
	for n: Node in monsters:
		var m: Monster = n as Monster
		if m.is_dead or m.state == Monster.State.INACTIVE:
			continue
		var d: float = m.position.distance_to(p.position)
		if d < best:
			best = d
			target = m
	if target == null:
		if _stage.phase == FloorStage.Phase.GO:
			Input.action_press("move_right")
		return
	var side: float = -1.0 if target.position.x > p.position.x else 1.0
	var goal: Vector2 = target.position + Vector2(28.0 * side, 0)
	var diff: Vector2 = goal - p.position
	var in_range: bool = absf(diff.x) < 14.0 and absf(diff.y) < 5.0
	# 가끔 점프 공격·회피도 써 봄
	_attack_tick += 1
	if in_range or (absf(target.position.x - p.position.x) < 40.0 and absf(diff.y) < 5.0):
		if (p.facing > 0) != (target.position.x > p.position.x):
			Input.action_press("move_right" if target.position.x > p.position.x else "move_left")
		elif p.can_use_skill("ultimate") and _stage.enemies_in_circle(p.position, 120.0).size() >= 2:
			Input.action_press("ultimate")
			_skills_used += 1
		elif _attack_tick % 45 == 0:
			var slot: String = ["skill_1", "skill_2", "skill_3", "skill_4"].pick_random()
			if p.can_use_skill(slot):
				Input.action_press(slot)
				_skills_used += 1
		elif p.state == Player.State.JUMP:
			if p.z > 20.0:
				Input.action_press("attack_light")   # 점프 공격
		elif target.state == Monster.State.WINDUP and p.state in [Player.State.IDLE, Player.State.MOVE] and randf() < 0.5:
			Input.action_press("dodge")
			_dodges += 1
		elif _attack_tick % 200 < 40 and p.state in [Player.State.IDLE, Player.State.MOVE]:
			Input.action_press("jump")
			_jumps += 1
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


func _finish(ok: bool, why: String) -> void:
	var p: Player = _stage.leader
	print("[Test] 결과: %s (%s)" % ["통과" if ok else "실패", why])
	print("[Test] 시간 %.1fs, 처치 %d, 받은 피격 %d, 남은 HP %d/%d, 최대 콤보 %d타, 점프 %d, 회피 %d, 히트스톱 %s" % [
		_time, _kills, _hits_taken, p.hp, p.max_hp, _max_combo, _jumps, _dodges, "있음" if _hitstop_seen else "없음"])
	var alive: int = _stage.allies().size()
	print("[Test] 리더 스킬 버튼 %d번, 살아남은 파티 %d/%d" % [_skills_used, alive, _stage.party.size()])
	for m: Player in _stage.party:
		print("[Test]   %s: 준 피해 %d, 스킬 %d번, HP %d/%d" % [m.class_id, m.damage_dealt, m.skills_cast, m.hp, m.max_hp])
	var anims: Array = _anims_seen.keys()
	anims.sort()
	print("[Test] 재생된 동작: %s" % ", ".join(anims))
	Engine.time_scale = 1.0
	get_tree().quit(0 if ok else 1)
