extends Node
## 자동 플레이 테스트. 봇이 리더를 조작하고(입력 액션을 눌러서), 나머지 4명은 AI 동료로 층을 깬다.
## 실행 (game 폴더에서, 빨리 감기):
##   godot --headless --path . --fixed-fps 60 res://tests/autoplay.tscn                    (1층)
##   godot --headless --path . --fixed-fps 60 res://tests/autoplay.tscn -- --floors=1-20    (여러 층)
##   창 모드 + -- --shots=폴더 면 화면도 캡처
##   -- --level=20 --grade=B : 테스트 파티 레벨·등급 (없으면 tuning의 party.fallback_level·fallback_grade)
##   -- --curve : 층마다 기획서 권장 레벨(4-2 난이도 곡선: 20층 Lv10, 40층 Lv20 사이를 직선으로)과
##                기대 등급(tuning balance.expected_grade)으로 — 밸런스 측정용
##   -- --repeat=5 : 층마다 여러 번 돌려 클리어율·평균 시간·평균 생존을 층별 표로 (밸런스 측정용)
##   -- --difficulty=0|1|2 : 쉬움·보통·어려움,  -- --level_add=2 : --curve 레벨 +2
##   -- --enh=3 : 테스트 파티 무기·방어구 강화 단계 (등급 상한까지, 강화 효과 측정용)
##   -- --opts : 파티 장비에 등급만큼 추가 옵션을 뽑아 붙임 (옵션 밸런스 측정용)
##   -- --roster=fighter,squire,dwarf : 테스트 파티 구성 (하위 캐릭터 포함, 새 게임 파티 측정용)
##   -- --shield_mult=0.5 : 드래곤 속성 보호막이 받는 피해 배율을 바꿔 봄 (tuning difficulty.shield_damage_mult, 측정용)
##   -- --unmet_shield=1 : 조건 미달 보호막을 켬/끔(0) (난이도 표 대신, 측정용)
##   -- --unmet_damage=0 :조건 미달일 때 받는 피해 증가를 바꿔 봄 (difficulty_combat under_requirement 대신, 측정용)
##   -- --tune=monsters.9.poison_touch=0.15 : tuning 값 하나를 이번 실행에서만 바꿈 (측정용)
##   -- --locale=en : 화면 언어 (ko·en·zh_CN, 스토어 스크린샷용)
##   -- --set=jade:3 : 신화 세트를 무기·방어구·반지 순으로 3부위 끼고 출진 (세트 효과 측정용, plain:3 = 세트 없는 신화 등급 장비)
##   -- --advance=fighter:warlord,elf:ranger : 전직한 모습·스킬로,  -- --ults : 2.5초마다 한 명씩 필살기 (컷인 확인용)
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
var _curve: bool = false
var _level_add: int = 0   # --curve 레벨에 더함 (어려움은 반복을 더 해서 권장 레벨보다 높음)
var _repeat: int = 1
var _set: String = ""
var _set_pieces: int = 0
var _opts: bool = false
var _enh: int = 0
var _roster: Array = []
var _advance: Dictionary = {}   # --advance=fighter:warlord,elf:ranger : 전직한 모습·스킬로
var _ults: bool = false       # --ults : 2.5초마다 한 명씩 돌아가며 필살기 (컷인 확인용)
var _ult_next: float = 3.0
var _ult_who: int = 0
var _stats: Dictionary = {}   # 층 -> {runs, clears, time, alive}
var _locale: String = ""      # --locale=en : 화면 언어 (스토어 스크린샷용)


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
		elif arg == "--curve":
			_curve = true
		elif arg.begins_with("--level_add="):
			_level_add = int(arg.trim_prefix("--level_add="))
		elif arg.begins_with("--repeat="):
			_repeat = maxi(1, int(arg.trim_prefix("--repeat=")))
		elif arg.begins_with("--roster="):
			_roster = Array(arg.trim_prefix("--roster=").split(",", false))
		elif arg.begins_with("--advance="):
			for pair: String in arg.trim_prefix("--advance=").split(",", false):
				_advance[pair.get_slice(":", 0)] = pair.get_slice(":", 1)
		elif arg == "--ults":
			_ults = true
		elif arg.begins_with("--enh="):
			_enh = int(arg.trim_prefix("--enh="))
		elif arg == "--opts":
			_opts = true
		elif arg.begins_with("--set="):
			var sp: PackedStringArray = arg.trim_prefix("--set=").split(":")
			_set = sp[0]
			_set_pieces = int(sp[1]) if sp.size() > 1 else 3
		elif arg.begins_with("--tune="):
			TuneArg.apply(arg.trim_prefix("--tune="))
		elif arg.begins_with("--difficulty="):
			GameState.difficulty = int(arg.trim_prefix("--difficulty=")) as GameState.Difficulty
		elif arg.begins_with("--unmet_damage="):
			DifficultyRules.test_damage_taken = float(arg.trim_prefix("--unmet_damage="))
		elif arg.begins_with("--unmet_shield="):
			DifficultyRules.test_shield = int(arg.trim_prefix("--unmet_shield="))
		elif arg.begins_with("--shield_mult="):
			DataDB.get_tuning()["difficulty"]["shield_damage_mult"] = float(arg.trim_prefix("--shield_mult="))
		elif arg.begins_with("--locale="):
			_locale = arg.trim_prefix("--locale=")
	if _repeat > 1:
		var rep: Array[int] = []
		for f: int in _floors:
			for i: int in _repeat:
				rep.append(f)
		_floors = rep
	_start_floor()


## 기획서 권장 레벨 (data/difficulty_curve.csv '섹터 끝' 층의 '권장 레벨' 사이를 직선으로, 1층 = Lv1)
static func curve_level(floor_num: int) -> int:
	var pts: Array = [[1, 1]]
	for row: Dictionary in DataDB.get_table("difficulty_curve"):
		var vals: Array = row.values()
		pts.append([int(DataDB.parse_number_at(String(vals[0]), 0, 0)), int(DataDB.parse_number_at(String(vals[1]), 0, 1))])
	for i: int in range(1, pts.size()):
		if floor_num <= int(pts[i][0]):
			var a: Array = pts[i - 1]
			var b: Array = pts[i]
			return roundi(lerpf(float(a[1]), float(b[1]), float(floor_num - int(a[0])) / float(int(b[0]) - int(a[0]))))
	return int(pts[-1][1])


## 기대 등급: tuning balance.expected_grade_by_difficulty[난이도] [[이 층까지, 등급], ...]
static func curve_grade(floor_num: int) -> String:
	var bal: Dictionary = DataDB.get_tuning()["balance"]
	var table: Array = bal.get("expected_grade_by_difficulty", {}).get(str(int(GameState.difficulty)), bal["expected_grade"])
	for step: Array in table:
		if floor_num <= int(step[0]):
			return String(step[1])
	return "C"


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
	_stage.fallback_level_override = curve_level(_floors[_index]) + _level_add if _curve else _level
	_stage.fallback_grade_override = curve_grade(_floors[_index]) if _curve else _grade
	_stage.fallback_set = _set
	_stage.fallback_set_pieces = _set_pieces
	_stage.fallback_opts = _opts
	_stage.fallback_enh = _enh
	if not _roster.is_empty():
		_stage.roster_override = _roster
	_stage.advance_override = _advance
	if _locale != "":
		TranslationServer.set_locale(_locale)   # 상태 화면이 만들어지기 전에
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
	_stage.lead_favored()   # 사람처럼 스테이지에 유리한 직업으로 바꿔 조작 (Tab, 2026-12-06)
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
	if _ults and _time >= _ult_next and _stage.nearest_enemy(_stage.leader.position, 260.0) != null:
		var who: Player = _stage.party[_ult_who % _stage.party.size()]
		who.ult = 100.0
		if who.try_skill("ultimate"):
			_ult_who += 1
			_ult_next = _time + 2.5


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
	var cr: Dictionary = DataDB.get_tuning().get("combat_range", {})
	if cr.get("basic_shot", {}).has(p.class_id):   # 2026-12-06 쏘는 직업은 자기 거리 띠 + 몸 반폭에서
		reach = float(cr["bands"][String(cr["class_band"][p.class_id])]["distance"]) + target.body_half()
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
	var s: Dictionary = _stats.get(_stage.floor_num, {"runs": 0, "clears": 0, "time": 0.0, "alive": 0, "type": _stage.plan["type"],
			"level": _stage.party[0].level, "grade": _stage.party[0].grade})
	s["runs"] += 1
	s["clears"] += 1 if ok else 0
	s["time"] += _time
	s["alive"] += alive
	_stats[_stage.floor_num] = s
	_index += 1
	if _index >= _floors.size():
		if _repeat > 1:
			print("[Balance] 층  유형           Lv 등급  클리어  평균시간  평균생존")
			var keys: Array = _stats.keys()
			keys.sort()
			for f: int in keys:
				var t: Dictionary = _stats[f]
				print("[Balance] %2d  %-13s %3d  %-3s  %d/%d   %6.1fs   %.1f" % [f, t["type"], t["level"], t["grade"], t["clears"], t["runs"],
						float(t["time"]) / t["runs"], float(t["alive"]) / t["runs"]])
		print("[Autoplay] 결과: %d층 중 %d층 실패, 히트스톱 %s" % [_floors.size(), _fails, "있음" if _hitstop_seen else "없음"])
		_release_all()
		Engine.time_scale = 1.0
		get_tree().quit(0 if _fails == 0 else 1)
		return
	_start_floor()
