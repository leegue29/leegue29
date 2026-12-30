extends Node
## 전투 자리 점검 (2026-12-14 사용자 요청):
## 1) 원거리 캐릭터(거리 띠 ranged)는 늘 가장 앞 근접 아군보다 뒤에서 싸움 (근·원거리 둘 다 쓰는 중거리 mid는 예외)
## 2) 싸움 중(구역 고정 화면) 아군은 화면 오른쪽 1/5 안으로 들어가지 않음 (battle_line.fight_right_ratio)
## 자동 전투로 실제 층을 돌며 프레임마다 위치를 셈.
##   godot --headless --path . --fixed-fps 60 res://tests/battle_line_check.tscn [-- --floor=8 --adv --report]
##   기본은 3층(일반 몬스터)·10층(돌진하는 중간 보스)을 차례로. --report는 판정 없이 수치와 위치만 출력

const TIME_LIMIT: float = 150.0

var _fails: int = 0
var _stage: FloorStage
var _time: float = 0.0
var _frames: int = 0          # 근접·원거리 아군과 적이 모두 화면에 있는 싸움 프레임
var _ranged_front: int = 0    # 원거리가 근접 앞줄보다 앞이거나 같은 자리 (gap < min_gap)
var _gap_sum: float = 0.0
var _right_frames: int = 0    # 아군이 오른쪽 1/5 안에 있는 프레임
var _fight_frames: int = 0
var _x_sum: float = 0.0       # 아군 평균 x (화면 왼쪽 기준 비율)
var _floor: int = 8
var _floors: Array[int] = [3, 10]
var _close: int = 0           # 원거리가 가장 가까운 적과 50px 안
var _adv: bool = false        # 전직 파티 (체험판처럼)
var _report: bool = false
var _shot: String = ""        # --shot=경로 : 싸움 화면을 --shot_at=초,초 에 PNG로 (창 모드로 실행)
var _shot_at: PackedFloat64Array = []
var _shot_auto: int = 0       # --shot_auto=N : 층마다 몬스터가 3마리 이상 화면에 있을 때 1.5초 간격으로 N장
var _shot_left: int = 0
var _shot_next: float = 0.0


func _ok(cond: bool, text: String) -> void:
	print("[BattleLineCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--floor="):
			_floors = [int(a.trim_prefix("--floor="))]
		elif a == "--adv":
			_adv = true
		elif a.begins_with("--shot="):
			_shot = a.trim_prefix("--shot=")
		elif a.begins_with("--shot_at="):
			for t: String in a.trim_prefix("--shot_at=").split(","):
				_shot_at.append(float(t))
		elif a.begins_with("--shot_auto="):
			_shot_auto = int(a.trim_prefix("--shot_auto="))
		elif a == "--report":
			_report = true
		elif a.begins_with("--tune="):
			TuneArg.apply(a.trim_prefix("--tune="))
	SaveManager.use_dir("user://test_saves/battle_line/")
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var roster: Array = [GameState.profile["roster"][0]]
	var advs: Dictionary = {"elf": "ranger", "dwarf": "rune_breaker", "mage": "archmage", "thief": "assassin"}
	for id: String in ["elf", "dwarf", "mage", "thief"]:
		var c: Dictionary = Collection.add_char(id, "B")
		c["level"] = 20
		if _adv:
			c["advance"] = advs[id]
		roster.append(c["uid"])
	var f: Dictionary = Collection.char_by_uid(int(roster[0]))
	f["grade"] = "B"
	f["level"] = 20
	GameState.profile["roster"] = roster
	_start_next()


func _start_next() -> void:
	if _stage != null:
		_stage.queue_free()
		_stage = null
	_floor = _floors.pop_front()
	_time = 0.0
	_shot_left = _shot_auto
	_shot_next = 0.0
	GameState.in_battle = false
	GameState.current_floor = _floor
	_stage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	_stage.floor_override = _floor
	add_child(_stage)
	_stage.auto_battle = true


func _physics_process(_delta: float) -> void:
	if _stage == null:
		return
	_time += 1.0 / 60.0
	if _shot != "" and not _shot_at.is_empty() and _time >= _shot_at[0]:
		var at: float = _shot_at[0]
		_shot_at.remove_at(0)
		_save_shot("%s_%dF_%02d.png" % [_shot.get_basename(), _floor, roundi(at)])
	if _shot != "" and _shot_left > 0 and _time >= _shot_next and _stage.phase == FloorStage.Phase.FIGHT and _stage.enemies_on_screen().size() >= (1 if _stage.boss != null else 3):
		_shot_left -= 1
		_shot_next = _time + 1.5
		_save_shot("%s_%dF_%d.png" % [_shot.get_basename(), _floor, _shot_auto - _shot_left])
	var line: Dictionary = DataDB.get_tuning().get("battle_line", {})
	var min_gap: float = float(line.get("ranged_min_gap", 20))
	var ratio: float = float(line.get("fight_right_ratio", 0.8))
	if _stage.phase == FloorStage.Phase.FIGHT and not _stage.enemies_on_screen().is_empty():
		var left: float = _stage._camera.position.x - FloorStage.VIEW_W / 2.0
		_fight_frames += 1
		if _report and _fight_frames % 30 == 0:
			var parts: PackedStringArray = []
			for p: Player in _stage.allies():
				parts.append("%s%s:%d/%s" % [p.class_id, "*" if p == _stage.leader else "", roundi(p.position.x - left), Player.State.keys()[p.state]])
			for m: Node2D in _stage.enemies_on_screen():
				var mm: Monster = m as Monster
				parts.append("M%s%s:%d/%s/%s" % ["B" if mm.is_boss else "", mm.monster_id if "monster_id" in mm else "", roundi(m.position.x - left), Monster.State.keys()[mm.state], String(mm._cfg.get("kind", ""))])
			print("[Pos] ", " ".join(parts))
		for p: Player in _stage.allies():
			if p.is_dead:
				continue
			_x_sum += (p.position.x - left) / FloorStage.VIEW_W
			if p.position.x > left + FloorStage.VIEW_W * ratio + 1.0:
				_right_frames += 1
			var near: Node2D = _stage.nearest_enemy(p.position, 9999.0)
			if p.band() == "ranged" and near != null and p.state != Player.State.DODGE:
				# 적 쪽 방향 기준 가장 앞 근접 아군과의 간격 (적이 왼쪽이면 반대로)
				var dir: float = 1.0 if near.position.x >= p.position.x else -1.0
				var fr: float = NAN
				for q: Player in _stage.allies():
					if q.band() == "melee" and not q.is_dead and (is_nan(fr) or (q.position.x - fr) * dir > 0.0):
						fr = q.position.x
				if is_nan(fr):
					continue
				_frames += 1
				var gap: float = (fr - p.position.x) * dir
				_gap_sum += gap
				if gap < min_gap:
					_ranged_front += 1
				if absf(near.position.x - p.position.x) < 50.0:
					_close += 1
				if _report and _frames % 8 == 0 and (gap < min_gap or absf(near.position.x - p.position.x) < 50.0):
					print("[Bad] %.1fs %s x%d hp%d%% %s 앞줄%d 적%d(%s) bounds%d~%d" % [_time, p.class_id, roundi(p.position.x - left), roundi(100.0 * p.hp / p.max_hp), Player.State.keys()[p.state],
						roundi(fr - left), roundi(near.position.x - left), Monster.State.keys()[(near as Monster).state], roundi(p.move_bounds.position.x - left), roundi(p.move_bounds.end.x - left)])
	if _stage.phase in [FloorStage.Phase.CLEAR, FloorStage.Phase.OVER] or _time > TIME_LIMIT:
		print("[BattleLineCheck] %d층 끝 (%.0f초, %s)" % [_floor, _time, FloorStage.Phase.keys()[_stage.phase]])
		if _floors.is_empty():
			_finish()
		else:
			_start_next()


func _save_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[BattleLineCheck] 화면 저장: ", path)


func _finish() -> void:
	set_physics_process(false)
	var allies: int = maxi(1, _stage.allies().size())
	var front_rate: float = float(_ranged_front) / float(maxi(1, _frames))
	var right_rate: float = float(_right_frames) / float(maxi(1, _fight_frames * allies))
	print("[BattleLineCheck] 마지막 %d층 합계 %.0f초 %s, 싸움 %d프레임, 원거리 앞줄 간격 평균 %.0fpx, 근접보다 앞·같은 자리 %.1f%%, 오른쪽 1/5 %.1f%%, 아군 평균 위치 화면 %.0f%%, 원거리가 적 50px 안 %.1f%%" % [
		_floor, _time, FloorStage.Phase.keys()[_stage.phase], _fight_frames, _gap_sum / maxf(1.0, float(_frames)), front_rate * 100.0, right_rate * 100.0,
		_x_sum / maxf(1.0, float(_fight_frames * allies)) * 100.0, float(_close) / float(maxi(1, _frames)) * 100.0])
	if not _report:
		_ok(_fight_frames > 300, "싸움을 충분히 봄 (%d프레임)" % _fight_frames)
		_ok(front_rate <= 0.08, "원거리가 근접 앞줄과 같은 자리이거나 앞인 때가 8%% 이하, 구역 넘어갈 때 잠깐뿐 (%.1f%%)" % (front_rate * 100.0))
		_ok(float(_close) / float(maxi(1, _frames)) <= 0.02, "원거리가 적 50px 안에서 싸운 때가 2%% 이하 (%.1f%%)" % (float(_close) / float(maxi(1, _frames)) * 100.0))
		var line: Dictionary = DataDB.get_tuning()["battle_line"]
		_ok(float(line["ranged_behind_melee"]) >= 50.0 and line["behind_bands"] == ["ranged"], "설정: 원거리만 근접 뒤 50px 이상 (중거리는 예외)")
		_ok(right_rate <= 0.01, "싸움 중 아군이 오른쪽 1/5에 들어간 때가 1%% 이하 (%.1f%%)" % (right_rate * 100.0))
	GameState.in_battle = false
	print("[BattleLineCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
