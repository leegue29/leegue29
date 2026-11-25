class_name AiBrain
extends RefCounted
## AI 동료 (기획서 2-7). 사람과 같은 '입력'을 만들어 Player에 넘긴다. 성향은 3단계 중 '공격형'만.
## - 적이 없으면 리더 뒤 자리로 따라감
## - 근접 직업은 가까이 붙어 콤보, 원거리 직업(마법사·엘프)은 거리를 두고 스킬 위주
## - 스킬은 몇 초에 한 번, 필살기는 적이 여럿일 때. 적이 공격 예고를 하면 가끔 가드·회피

var me: Player
var _cfg: Dictionary = {}
var _ranged: bool = false
var _skill_timer: float = 0.0
var _attack_timer: float = 0.0
var _react: Dictionary = {}   # 반응한 적 -> true (한 번 예고에 한 번만)


func _init(owner: Player) -> void:
	me = owner
	_cfg = DataDB.get_tuning()["ai"]
	_ranged = owner.class_id in DataDB.get_tuning()["ranged_classes"]
	_skill_timer = randf_range(0.5, 1.5)


func _empty() -> Dictionary:
	return {"move": Vector2.ZERO, "just": {}, "guard": false, "run": false}


func think(delta: float) -> Dictionary:
	var out: Dictionary = _empty()
	var stage: FloorStage = me.stage
	if stage == null or not me.controls_enabled:
		return out
	_skill_timer -= delta
	_attack_timer -= delta
	var target: Monster = stage.nearest_enemy(me.position, 9999.0) as Monster
	if target == null:
		_follow_leader(out, stage)
		return out

	var dx: float = target.position.x - me.position.x
	var dy: float = target.position.y - me.position.y
	var side: float = -signf(dx) if dx != 0.0 else -1.0
	var want_dist: float = float(_cfg["ranged_distance"] if _ranged else _cfg["melee_distance"])
	var goal: Vector2 = Vector2(target.position.x + want_dist * side, target.position.y + _lane_offset())
	var diff: Vector2 = goal - me.position

	# 적이 공격 예고 중이면 가드·회피 (가까울 때만)
	if target.state == Monster.State.WINDUP and absf(dx) < 50.0 and not _react.has(target):
		_react[target] = true
		var roll: float = randf()
		if roll < float(_cfg["dodge_chance"]):
			out["just"]["dodge"] = true
			out["move"] = Vector2(-signf(dx), 0)
			return out
		elif roll < float(_cfg["dodge_chance"]) + float(_cfg["guard_chance"]):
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
			var iv: Array = _cfg["skill_interval"]
			_skill_timer = randf_range(float(iv[0]), float(iv[1]))
			out["move"] = Vector2(signf(dx), 0)   # 적 쪽을 보게
			return out

	# 자리 잡기 → 공격
	var in_line: bool = absf(dy) <= 5.0
	var in_range: bool = absf(absf(dx) - want_dist) <= 14.0 or (not _ranged and absf(dx) <= want_dist + 10.0)
	if in_line and in_range:
		if (me.facing > 0) != (dx > 0):
			out["move"] = Vector2(signf(dx), 0)
		elif not _ranged or absf(dx) < 50.0:
			if _attack_timer <= 0.0:
				out["just"]["attack_light"] = true
				_attack_timer = 0.12
	else:
		out["move"] = Vector2(
			signf(diff.x) if absf(diff.x) > 4.0 else 0.0,
			signf(diff.y) if absf(diff.y) > 3.0 else 0.0)
	return out


## 동료끼리 겹치지 않게 깊이 방향으로 조금씩 비켜 섬
func _lane_offset() -> float:
	return float([0, -8, 8, -14, 14][me.party_index % 5])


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
	var goal: Vector2 = leader.position + Vector2(float(off[0]) * leader.facing, float(off[1]))
	var diff: Vector2 = goal - me.position
	out["move"] = Vector2(
		signf(diff.x) if absf(diff.x) > 10.0 else 0.0,
		signf(diff.y) if absf(diff.y) > 6.0 else 0.0)
	if absf(diff.x) > 120.0:
		out["run"] = true


func _pick_skill(stage: FloorStage, target: Monster, adx: float, ady: float) -> String:
	var near: int = stage.enemies_in_circle(me.position, 120.0).size()
	if me.can_use_skill("ultimate") and near >= int(_cfg["ult_min_enemies"]):
		return "ultimate"
	var options: Array[String] = []
	for slot: String in Player.SKILL_SLOTS:
		if not me.can_use_skill(slot):
			continue
		var c: Dictionary = Skills.cfg(me.skills[slot]["id"])
		var kind: String = c.get("kind", "")
		var ok: bool = false
		match kind:
			"melee", "circle", "target_area", "dash":
				ok = adx <= float(c.get("range", c.get("radius", c.get("distance", 60)))) + 10.0 and ady <= 10.0
			"projectile":
				ok = ady <= 10.0 and adx <= 260.0
			"chain", "teleport", "summon", "screen":
				ok = adx <= 200.0
			"buff":
				ok = near >= 2
			"heal":
				ok = stage.party_needs_heal()
			"counter":
				ok = target.state == Monster.State.WINDUP and adx <= 50.0
		if ok:
			options.append(slot)
	return options.pick_random() if not options.is_empty() else ""
