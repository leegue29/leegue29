class_name AiBrain
extends RefCounted
## AI 동료 (기획서 2-7). 사람과 같은 '입력'을 만들어 Player에 넘긴다.
## 성향 (me.stance, 수치는 tuning ai_stances): 공격형(attack) 가까운 적부터 몰아침 / 방어형(defend) 리더 곁을 지키며
## 리더에게 붙은 적을 노리고 가드·회피 많음, HP 낮으면 물러남 / 지원형(support) 떨어져서 회복·버프 스킬 먼저, 필살기는 아낌.
## - 적이 없으면 리더 뒤 자리로 따라감
## - 근접 직업은 가까이 붙어 콤보, 원거리 직업(마법사·엘프)은 거리를 두고 스킬 위주
## - 줄 배치 (me.row, tuning formation): 1열은 붙어서 기본 공격·근접 스킬, 2열은 떨어져 회복·버프·보조 스킬,
##   3열은 멀리서 원거리 스킬만. 2·3열은 적이 바짝 붙었을 때만 기본 공격 (근접 타격과 스킬이 섞이지 않게)
## - 스킬은 몇 초에 한 번, 필살기는 적이 여럿일 때. 적이 공격 예고를 하면 가끔 가드·회피

var me: Player
var _cfg: Dictionary = {}
var _ranged: bool = false      # 중·원거리 직업 (근접 아군 뒤에 섬)
var _band: String = "melee"    # 전투 거리 띠 (tuning combat_range.class_band)
var _band_dist: float = 0.0
var _body_gap: bool = false    # 상대 몸 반폭을 거리에 더함
var _shoots: bool = false      # 기본 공격이 투사체 (combat_range.basic_shot)
var _skill_timer: float = 0.0
var _attack_timer: float = 0.0
var _react: Dictionary = {}   # 반응한 적 -> true (한 번 예고에 한 번만)
var _st: Dictionary = {}      # 성향 수치
var _row: Dictionary = {}     # 줄 역할 수치 (formation.rows)
var _form: Dictionary = {}
var _back_time: float = 0.0    # 뒷자리로 달려가는 중인 시간 (battle_line.step_back)
var _back_rest: float = 0.0    # 못 가서 쉬는 시간


func _init(owner: Player) -> void:
	me = owner
	_cfg = DataDB.get_tuning()["ai"]
	var cr: Dictionary = DataDB.get_tuning().get("combat_range", {})
	_band = owner.band()   # 전직하면 갈래 띠·사거리 (전직기획 2장)
	_band_dist = owner.band_distance()
	_body_gap = _band in cr.get("body_gap_bands", [])
	_shoots = not owner.shot_cfg().is_empty()
	_ranged = _band != "melee"
	_skill_timer = randf_range(0.5, 1.5)
	_form = DataDB.get_tuning()["formation"]
	set_row(owner.row)
	set_stance(owner.stance)


func set_row(row: int) -> void:
	var rows: Dictionary = _form["rows"]
	_row = rows.get(str(row), rows["1"])


func set_stance(stance: String) -> void:
	var all: Dictionary = DataDB.get_tuning()["ai_stances"]
	_st = all.get(stance, all[String(all["default"])])


## 노릴 적: 방어·지원형은 리더에게 가장 가까운 적, 리더에게서 leash 밖이면 안 쫓음
func _pick_target(stage: FloorStage) -> Monster:
	var leader: Player = stage.leader
	var from: Vector2 = leader.position if _st.get("protect_leader", false) and leader != null and leader != me else me.position
	var t: Monster = stage.nearest_enemy(from, 9999.0) as Monster
	var leash: float = float(_st.get("leash", 0))
	if t != null and leash > 0.0 and leader != null and leader != me and t.position.distance_to(leader.position) > leash:
		return null
	return t


func _empty() -> Dictionary:
	return {"move": Vector2.ZERO, "just": {}, "guard": false, "run": false}


func think(delta: float) -> Dictionary:
	var out: Dictionary = _empty()
	var stage: FloorStage = me.stage
	if stage == null or not me.controls_enabled:
		return out
	_skill_timer -= delta
	_attack_timer -= delta
	if _seek_campfire(out, stage):
		return out
	if _escape_hazard(out, stage):
		return out
	var target: Monster = _pick_target(stage)
	# 12-30: 원거리는 싸움 중·웨이브 사이엔 근접 앞줄보다 뒤에 있는 상자만 부숨 (앞줄을 앞질러 나가지 않게 — 앞쪽 상자는 근접이)
	var has_front: bool = _band in (DataDB.get_tuning().get("battle_line", {}).get("behind_bands", []) as Array) and not is_nan(_melee_front(stage, -1.0))
	var calm: bool = stage.enemies_on_screen().is_empty() and stage.phase != FloorStage.Phase.WAVE_BREAK
	if _seek_breakable(out, stage, target, INF if calm or not has_front else _melee_front(stage, -1.0)):
		return out
	if target == null:
		_follow_leader(out, stage)
		return out

	var dx: float = target.position.x - me.position.x
	var dy: float = target.position.y - me.position.y
	var line: Dictionary = DataDB.get_tuning().get("battle_line", {})
	# 2026-12-06: 아군은 늘 적의 왼쪽(party_side)에서 싸움 — 적 오른쪽에 있으면 왼쪽으로 돌아옴
	var side: float = float(line.get("party_side", 0)) if int(line.get("party_side", 0)) != 0 else (-signf(dx) if dx != 0.0 else -1.0)
	var want_dist: float = float(_row["distance"]) + float(_st.get("distance_add", 0))   # 줄이 정한 거리
	if _ranged:   # 2026-12-06 중·원거리 직업은 1열이어도 자기 거리 띠만큼 (combat_range.bands)
		want_dist = maxf(want_dist, _band_dist)
	if _body_gap:   # 큰 보스는 몸 반폭만큼 더 떨어져서 (몸 아래로 들어가지 않게)
		want_dist += target.body_half()
	# HP가 낮으면 물러남 (방어·지원형): 적 반대쪽으로 거리를 벌리고 스킬만
	var low: bool = float(me.hp) < float(me.max_hp) * float(_st.get("retreat_hp", 0.0))
	if low:
		want_dist = maxf(want_dist, float(_cfg["ranged_distance"]))
	var behind_band: bool = _band in (line.get("behind_bands", ["ranged", "mid"]) as Array)   # 근접 뒤에 서는 띠 (12-14: 원거리만)
	# 12-14: 원거리는 적 왼쪽 자리가 화면 밖이면(돌진한 보스가 왼쪽 끝에 붙음) 적 오른쪽으로 — 화면 끝에 몰려 적 바로 옆에서 쏘지 않게
	if behind_band and _ranged:
		var spot: float = target.position.x + want_dist * side
		if spot < me.move_bounds.position.x or spot > me.move_bounds.end.x:
			side = -side
	var goal: Vector2 = Vector2(target.position.x + want_dist * side, target.position.y + _lane_offset())
	if _ranged and behind_band and line.has("ranged_behind_melee"):
		var front: float = _melee_front(stage, side)
		if not is_nan(front):
			var behind: float = front + float(line["ranged_behind_melee"]) * side
			goal.x = minf(goal.x, behind) if side < 0.0 else maxf(goal.x, behind)
	var diff: Vector2 = goal - me.position
	if has_front and _ranged and _step_back(out, stage, target, goal, side, line.get("step_back", {}), delta):
		return out

	# 적이 공격 예고 중이면 가드·회피 (가까울 때만)
	if target.state == Monster.State.WINDUP and absf(dx) < 50.0 and not _react.has(target):
		_react[target] = true
		var roll: float = randf()
		if roll < float(_st["dodge_chance"]):
			out["just"]["dodge"] = true
			out["move"] = Vector2(-signf(dx), 0)
			return out
		elif roll < float(_st["dodge_chance"]) + float(_st["guard_chance"]):
			out["guard"] = true
	if target.state != Monster.State.WINDUP:
		_react.erase(target)
	if me.state == Player.State.GUARD:
		out["guard"] = target.state in [Monster.State.WINDUP, Monster.State.ATTACK]
		return out

	# 필살기·스킬
	if _skill_timer <= 0.0:
		var slot: String = _pick_skill(stage, target, absf(dx), absf(dy))
		if slot != "":
			out["just"][slot] = true
			var iv: Array = _st["skill_interval"]
			_skill_timer = randf_range(float(iv[0]), float(iv[1])) * float(_row.get("skill_interval_mult", 1.0))
			out["move"] = Vector2(signf(dx), 0)   # 적 쪽을 보게
			return out

	# 자리 잡기 → 공격
	# 깊이 줄 맞춤: 자기 깊이 줄(_lane_offset)에 선 채로도 칠 수 있게 판정 허용 범위(depth_tolerance ±12) 안쪽이면 공격.
	# 예전엔 ±5라서 거의 안 움직이는 큰 보스(드래곤) 앞에서 옆 줄 동료가 서 있기만 했음 (7-13)
	var in_line: bool = absf(dy) <= float(_cfg.get("line_tolerance", 10))
	var melee_row: bool = bool(_row.get("basic_attack", true)) or _shoots   # 투사체 기본 공격은 2·3열에서도
	var cornered: bool = absf(dx) <= float(_form["self_defense"]) and in_line   # 2·3열인데 적이 바짝 붙음 → 기본 공격으로 버팀
	if cornered and (not melee_row or _shoots) and not low:   # 쏘는 직업도 바짝 붙으면 그 자리에서 버팀
		if (me.facing > 0) != (dx > 0):
			out["move"] = Vector2(signf(dx), 0)
		elif _attack_timer <= 0.0:
			out["just"]["attack_light"] = true
			_attack_timer = 0.12
		return out
	var in_range: bool = absf(absf(dx) - want_dist) <= 14.0 or (melee_row and absf(dx) <= want_dist + 10.0)
	if _shoots:   # 쏘는 직업: 띠 거리 -30 ~ +14 안이면 그 자리에서 쏘고, 더 붙으면 물러섬
		in_range = absf(dx) <= want_dist + 14.0 and absf(dx) >= want_dist - 30.0
	if in_line and in_range and not low:
		if (me.facing > 0) != (dx > 0):
			out["move"] = Vector2(signf(dx), 0)
		elif melee_row and (not _ranged or _shoots or absf(dx) < 50.0):
			if _attack_timer <= 0.0:
				out["just"]["attack_light"] = true
				_attack_timer = 0.12
	else:
		out["move"] = Vector2(
			signf(diff.x) if absf(diff.x) > 4.0 else 0.0,
			signf(diff.y) if absf(diff.y) > 3.0 else 0.0)
	return out


## 12-30 원거리 뒷자리 지키기: 근접 앞줄보다 앞이거나 적이 바짝 붙었으면 쏘지 않고 뒷자리(goal)로 달려감
func _step_back(out: Dictionary, stage: FloorStage, target: Monster, goal: Vector2, side: float, cfg: Dictionary, delta: float) -> bool:
	if cfg.is_empty():
		return false
	_back_rest -= delta
	if _back_rest > 0.0:
		return false
	var extra: float = float(cfg["release"]) if _back_time > 0.0 else 0.0
	var gap: float = (me.position.x - _melee_front(stage, side)) * side
	var near: float = (me.position.x - target.position.x) * side   # 적의 반대편에 있으면 음수
	var goal_x: float = clampf(goal.x, me.move_bounds.position.x, me.move_bounds.end.x)
	if (gap >= float(cfg["front_gap"]) + extra and near >= float(cfg["enemy_gap"]) + extra) or absf(goal_x - me.position.x) <= 6.0:
		_back_time = 0.0
		return false
	_back_time += delta
	if _back_time > float(cfg["max_time"]):
		_back_time = 0.0
		_back_rest = float(cfg["rest"])
		return false
	out["move"] = Vector2(signf(goal_x - me.position.x), 0.0)
	out["run"] = true
	return true


## 가장 앞(적 쪽)에 선 근접 아군의 x (없으면 NAN). side -1이면 적은 오른쪽이라 가장 큰 x
func _melee_front(stage: FloorStage, side: float) -> float:
	var front: float = NAN
	for p: Player in stage.allies():
		if p == me or p.band() != "melee":
			continue
		if is_nan(front) or (p.position.x > front if side < 0.0 else p.position.x < front):
			front = p.position.x
	return front


## 적 장판(독 웅덩이·얼음 장판 등) 위에 서 있으면 장판 가운데 반대쪽으로 걸어 나감 (tuning ai.hazard_escape)
func _escape_hazard(out: Dictionary, stage: FloorStage) -> bool:
	if not bool(_cfg.get("hazard_escape", false)):
		return false
	var h: Hazard = stage.enemy_hazard_at(me.position)
	if h == null:
		return false
	var away: Vector2 = me.position - h.position
	if away.length() < 1.0:
		away = Vector2(-1.0 if me.facing > 0 else 1.0, 0.0)
	out["move"] = Vector2(signf(away.x) if absf(away.x) > 1.0 else 0.0, signf(away.y) if absf(away.y) > 1.0 else 0.0)
	return true


## 7-20 빙결이 쌓이면 가까운 모닥불로 가서 녹을 때까지 곁에 섬 (tuning ai.campfire_*)
func _seek_campfire(out: Dictionary, stage: FloorStage) -> bool:
	if me.status.stacks("freeze") < int(_cfg.get("campfire_freeze_stacks", 4)):
		return false
	var c: Campfire = stage.nearest_campfire(me.position, float(_cfg.get("campfire_seek", 240)))
	if c == null:
		return false
	if stage.in_ellipse(me.position, c.position, c.radius * 0.7):
		return true   # 곁에 섰음: 가만히 녹임 (모닥불이 0.25초마다 풀어 줌)
	var diff: Vector2 = c.position - me.position
	out["move"] = Vector2(signf(diff.x) if absf(diff.x) > 4.0 else 0.0, signf(diff.y) if absf(diff.y) > 3.0 else 0.0)
	out["run"] = absf(diff.x) > 60.0
	return true


## 7-20 근처에 적이 없으면 화면 안의 감옥 우리·상자를 부숨 (tuning ai.break_*)
func _seek_breakable(out: Dictionary, stage: FloorStage, target: Monster, max_x: float = INF) -> bool:
	if target != null and target.position.distance_to(me.position) < float(_cfg.get("break_enemy_clear", 160)):
		return false
	var b: Breakable = stage.nearest_breakable(me.position, float(_cfg.get("break_seek", 220)), _cfg.get("break_kinds", []))
	if b == null or b.position.x > max_x:
		return false
	var dx: float = b.position.x - me.position.x
	var dy: float = b.position.y - me.position.y
	var side: float = -signf(dx) if dx != 0.0 else -1.0
	var goal: Vector2 = Vector2(b.position.x + float(_cfg["melee_distance"]) * side, b.position.y)
	var diff: Vector2 = goal - me.position
	if absf(dy) <= float(_cfg.get("line_tolerance", 10)) and absf(dx) <= float(_cfg["melee_distance"]) + 10.0:
		if (me.facing > 0) != (dx > 0):
			out["move"] = Vector2(signf(dx), 0)
		elif _attack_timer <= 0.0:
			out["just"]["attack_light"] = true
			_attack_timer = 0.12
	else:
		out["move"] = Vector2(signf(diff.x) if absf(diff.x) > 4.0 else 0.0, signf(diff.y) if absf(diff.y) > 3.0 else 0.0)
		out["run"] = absf(diff.x) > 80.0
	return true


## 동료끼리 겹치지 않게 깊이 방향으로 조금씩 비켜 섬 (tuning ai.lane_offsets, 공격 판정 깊이 범위 안쪽으로)
func _lane_offset() -> float:
	var lanes: Array = _cfg.get("lane_offsets", [0])
	return float(lanes[me.party_index % lanes.size()])


func _follow_leader(out: Dictionary, stage: FloorStage) -> void:
	var leader: Player = stage.leader
	if leader == me:
		# 자동 전투 리더: 구역을 다 잡았으면 다음 구역으로 걸어감
		if stage.phase == FloorStage.Phase.GO:
			out["move"] = Vector2(1, 0)
			out["run"] = true
		return
	if leader == null:
		return
	var offsets: Array = _cfg["follow_offsets"]
	var slot: int = stage.follower_slot(me)
	var off: Array = offsets[slot % offsets.size()]
	# 앞뒤는 줄 차이로 (리더가 3열이면 1열 동료는 리더 앞에 섬), 위아래는 동료 순서대로 비켜 섬
	var rows: Dictionary = _form["rows"]
	var lead_x: float = float(rows.get(str(leader.row), rows["1"])["follow_x"])
	var gap: float = float(_row["follow_x"]) - lead_x
	if is_zero_approx(gap):
		gap = float(_form["same_row_gap"])
	# 12-30: 앞은 리더가 보는 쪽이 아니라 적이 오는 쪽(party_side 반대). 리더가 뒤돌아 상자를 치면 원거리가 적 쪽에 서던 것
	var party_side: int = int(DataDB.get_tuning().get("battle_line", {}).get("party_side", 0))
	var ahead: float = float(-party_side) if party_side != 0 else float(leader.facing)
	var goal: Vector2 = leader.position + Vector2(gap * ahead, float(off[1]))
	var diff: Vector2 = goal - me.position
	out["move"] = Vector2(
		signf(diff.x) if absf(diff.x) > 10.0 else 0.0,
		signf(diff.y) if absf(diff.y) > 6.0 else 0.0)
	if absf(diff.x) > 120.0:
		out["run"] = true


func _pick_skill(stage: FloorStage, target: Monster, adx: float, ady: float) -> String:
	var near: int = stage.enemies_in_circle(me.position, 120.0).size()
	var half: float = target.body_half() if _body_gap else 0.0   # 큰 보스는 몸 가장자리까지만 닿으면 됨
	if me.can_use_skill("ultimate") and near >= int(_st["ult_min_enemies"]):
		return "ultimate"
	var options: Array[String] = []
	var support: Array[String] = []
	var preferred: Array[String] = []   # 이 줄의 역할에 맞는 스킬 (formation.rows.skill_kinds)
	var row_kinds: Array = _row.get("skill_kinds", [])
	for slot: String in Player.SKILL_SLOTS:
		if not me.can_use_skill(slot):
			continue
		var c: Dictionary = Skills.cfg(me.skills[slot]["id"])
		var kind: String = c.get("kind", "")
		var ok: bool = false
		match kind:
			"melee", "circle", "dash":
				ok = adx <= float(c.get("range", c.get("radius", c.get("distance", 60)))) + 10.0 + half and ady <= 10.0
			"target_area":
				ok = adx <= float(c.get("aim", c.get("range", c.get("radius", 60)))) + 10.0 + half and ady <= 10.0
			"projectile":
				ok = ady <= 10.0 and adx <= float(c.get("speed", 300)) * float(c.get("life", 0.9)) + half
			"chain", "teleport", "summon":
				ok = adx <= float(c.get("range", 200)) + half
			"screen":
				ok = adx <= 200.0 + half
			"buff":
				ok = near >= 2
			"heal":
				ok = stage.party_needs_heal()
			"counter":
				ok = target.state == Monster.State.WINDUP and adx <= 50.0 + half + (target.body_half() if target.is_boss else 0.0)
		if ok:
			options.append(slot)
			if kind in ["heal", "buff"]:
				support.append(slot)
			if kind in row_kinds:
				preferred.append(slot)
	if _st.get("support_first", false) and not support.is_empty():
		return support.pick_random()
	if not preferred.is_empty():
		return preferred.pick_random()
	return options.pick_random() if not options.is_empty() else ""
