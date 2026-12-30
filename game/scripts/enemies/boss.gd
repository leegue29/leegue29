class_name Boss
extends Monster
## 보스 (기획서 6-1~6-5). 공통 규칙은 data/boss_common_rules.csv:
##   HP = 같은 층 일반 몬 × 배율(정예 10, 중간 15, 하위 25, 드래곤 40), 페이즈 수, 공격 예고 시간,
##   그로기 게이지(가득 차면 다운), 드래곤 제한 시간(지나면 광폭화)
## 패턴은 tuning의 bosses[id].phases. 모든 공격은 예고(바닥 표시)를 먼저 보여 준 뒤 들어감.
## 흐름: APPROACH(패턴 고르고 자리 잡기) → WINDUP(예고) → ATTACK(실행) → RECOVER → …
## 패턴의 if_flag = [플래그, 값]이면 그 선택을 한 저장 데이터에서만 씀 (39층 배신한 영주).
## 난이도 (8-2): 예고 시간 ± (difficulty_combat boss_telegraph), 드래곤 광폭화 시간 (dragon_enrage).
## 드래곤 도전 조건 미달 (3-6): shield_active면 '속성 보호막'으로 받는 피해가 줄어듦 (FloorStage가 켬).
## 부위 파괴 (6-1): bosses[id].parts. 등 뒤(back)·점프 공격/스킬(air)로 친 피해가 부위에 쌓이고,
## 부수면 그 부위의 패턴(seals)이 봉인되고 그로기가 쌓임.

## 원본 몬스터에서 물려받지 않는 특성 (보스는 자기 규칙을 씀)
const DROP_TRAITS: Array[String] = ["regen", "stealth", "dormant", "death_blast", "berserk", "buff", "front_guard",
		"super_armor", "split", "revive", "tint", "scale", "guard_chance", "poison_touch"]

signal phase_changed(phase: int)

var boss_id: String = ""
var category: String = ""
var phase: int = 0
var phase_count: int = 1
var groggy: float = 0.0
var groggy_max: float = 300.0
var enraged: bool = false
var raging: bool = false      # 드래곤 2페이즈 분노 모드 (tuning dragon_rage, 2026-12-06)
var _ember_t: float = 0.0
var shield_active: bool = false
var parts: Array = []             # [{id, rule, hp, max_hp, seals, broken}]
var _sealed: Dictionary = {}      # 봉인된 패턴 kind

var _bcfg: Dictionary = {}
var _thresholds: Array[float] = []
var _telegraph_range: Vector2 = Vector2(1.2, 1.2)
var _groggy_time: float = 4.0
var _time_limit: float = 0.0
var _pattern: Dictionary = {}
var _pattern_cd: Dictionary = {}
var _action_time: float = 0.0
var _fight_time: float = 0.0
var _dive_targets: Array[Vector2] = []
var _rig: BossRig = BossRig.new()   # 부위 움직임 (config/boss_rigs.json)


func spawn_boss(id: String, pos: Vector2, floor_num: int) -> void:
	boss_id = id
	is_boss = true
	status.boss = true   # 쇠약: 보스는 이동 안 줄고 주는 피해 -12%
	is_elite = false
	is_training = false
	_bcfg = DataDB.get_tuning()["bosses"][id]
	category = _bcfg["category"]
	_cfg = Monster.config_for(_bcfg.get("source", "1"))
	_cfg["move_speed"] = (_bcfg["move_speed"] as Array).duplicate()   # 분노 때 바꾸므로 설정 표를 건드리지 않게 복사
	_cfg["knock_immune"] = true
	for k: String in DROP_TRAITS:
		_cfg.erase(k)
	if _bcfg.has("regen"):
		_cfg["regen"] = _bcfg["regen"]
	_scale = 1.0
	_apply_look(_bcfg["texture"], _bcfg["hurtbox"])
	_rig.attach(_sprite, String(_bcfg["texture"]).trim_prefix("res://assets/").trim_suffix(".png"))
	position = pos

	# 공통 규칙 (data/boss_common_rules.csv)
	var hp_mult: float = DataDB.parse_multiplier(_rule("hp_mult"), 10.0)
	var floors: Dictionary = DataDB.get_tuning()["floors"]
	max_hp = roundi(Combat.monster_hp(float(floors["reference_base_hp"]), floor_num) * hp_mult * Combat.difficulty_mult("monster_hp")
			* Combat.balance_hp_mult("boss", floor_num) 			* _balance_mult("hp")
			* Combat.difficulty_floor_mult("boss_hp_by_difficulty", floor_num) * Combat.retry_assist_mult(floor_num))   # 7-9 재조정 배율, 7-13 보스 종류·보스별, 12-01 난이도·층 구간
	hp = max_hp
	attack_power = Combat.monster_attack(float(DataDB.get_tuning()["monster_defaults"]["base_attack"]) * float(floors["boss_attack_mult"]), floor_num) \
			* Combat.difficulty_mult("monster_attack") \
			* float(DataDB.get_tuning()["balance"].get("boss_attack_by_difficulty", {}).get(str(int(GameState.difficulty)), 1.0)) 			* _balance_mult("attack")   # 7-11 난이도별, 7-13 보스 종류·보스별
	defense = 0.0
	phase_count = int(DataDB.parse_number_at(_rule("phases"), 0, 1))
	_thresholds = _phase_thresholds(_rule("phases"), phase_count)
	if _rage_on() and not _thresholds.is_empty():
		# 분노 모드가 있는 보스는 2페이즈가 HP hp_ratio(2/3)에서 시작
		_thresholds[0] = maxf(float(_rage_cfg().get("hp_ratio", _thresholds[0])), _thresholds[1] + 0.01 if _thresholds.size() > 1 else 0.0)
	var tel: String = _rule("telegraph")
	_telegraph_range = Vector2(DataDB.parse_number_at(tel, 0, 1.2), DataDB.parse_number_at(tel, 1, DataDB.parse_number_at(tel, 0, 1.2)))
	_groggy_time = DataDB.parse_number_at(DataDB.get_row("boss_common_rules", "item", "groggy").get("dragon", ""), 0, 4.0)
	var limit: String = _rule("time_limit")
	_time_limit = DataDB.parse_number_at(limit, 0, 0.0) * 60.0 if limit.contains("분") else 0.0
	if category == "dragon":
		_time_limit = DifficultyRules.dragon_enrage_seconds()
	var tel_add: float = DifficultyRules.telegraph_offset()
	_telegraph_range = Vector2(maxf(0.3, _telegraph_range.x + tel_add), maxf(0.3, _telegraph_range.y + tel_add))
	shield_active = false
	parts = []
	_sealed = {}
	for pc: Dictionary in _bcfg.get("parts", []):
		var php: float = float(max_hp) * float(pc.get("hp_ratio", 0.1))
		parts.append({"id": String(pc["id"]), "rule": String(pc.get("rule", "back")), "hp": php, "max_hp": php,
				"seals": String(pc.get("seals", "")), "broken": false, "skill_mult": float(pc.get("skill_mult", 1.0))})
	groggy_max = float(_bcfg.get("groggy", 300))

	# 속성·약점: 정예는 원본 몬, 나머지는 보스 표
	var ew: Dictionary = FloorInfo.boss_element(id)
	element = ew["element"]
	weakness = ew["weakness"]
	phase = 0
	groggy = 0.0
	enraged = false
	raging = false
	_ember_t = 0.0
	_fight_time = 0.0
	_pattern_cd.clear()
	_reset_runtime()
	z = 0.0
	_pick_pattern()
	_set_state(State.APPROACH)
	print("[Boss] %s(%s) HP %d 공격 %.0f 페이즈 %d %s 예고 %.1f~%.1f초 약점 %s" % [
		id, category, max_hp, attack_power, phase_count, str(_thresholds), _telegraph_range.x, _telegraph_range.y, weakness])


## 7-13 밸런스 배율: tuning balance.boss_category_<hp|attack>_mult[종류] × balance.boss_mult[보스 id][hp|attack]
## × (7-14) balance.boss_difficulty_mult[난이도][종류 또는 보스 id][hp|attack]
func _balance_mult(key: String) -> float:
	var bal: Dictionary = DataDB.get_tuning()["balance"]
	var by_cat: float = float(bal.get("boss_category_%s_mult" % key, {}).get(category, 1.0))
	var by_id: float = float(bal.get("boss_mult", {}).get(boss_id, {}).get(key, 1.0))
	var by_diff: Dictionary = bal.get("boss_difficulty_mult", {}).get(str(int(GameState.difficulty)), {})
	var d_cat: float = float(by_diff.get(category, {}).get(key, 1.0))
	var d_id: float = float(by_diff.get(boss_id, {}).get(key, 1.0))
	return by_cat * by_id * d_cat * d_id


func _rage_cfg() -> Dictionary:
	return DataDB.get_tuning().get("dragon_rage", {})


func _rage_on() -> bool:
	return category in _rage_cfg().get("categories", [])


## 분노 모드: 공격 소폭 ↑·이동 ↑, 그림 커지고 붉어지며 몸 둘레 불꽃, 부위 흔들림 ↑, 포효·화면 붉은 번쩍임·"분노!" 알림
func _enter_rage() -> void:
	var rc: Dictionary = _rage_cfg()
	raging = true
	attack_power *= float(rc.get("attack_mult", 1.0))
	var ms: float = float(rc.get("move_speed_mult", 1.0))
	_cfg["move_speed"] = (_cfg["move_speed"] as Array).map(func(v: Variant) -> float: return float(v) * ms)
	_scale *= float(rc.get("scale", 1.0))
	_sprite.scale = Vector2(_scale, _scale) * _art_scale
	_rig.amp_mult = float(rc.get("rig_amp_mult", 1.0))
	_rig.set_rage(1.0, Color.html(String(rc.get("glow_color", "ff5020"))))
	var glow: Color = Color.html(String(rc.get("glow_color", "ff5020")))
	stage.spawn_fx({"kind": "roar", "pos": _mouth(), "radius": 90.0, "color": glow, "life": 0.9})
	stage.spawn_fx({"kind": "shockwave", "pos": position, "radius": 140.0, "color": glow, "life": 0.7})
	stage.add_shake(9.0)
	stage.boss_rage_alert(self, glow)
	print("[Boss] 분노 모드 (공격 ×%.2f)" % float(rc.get("attack_mult", 1.0)))


func _rule(item: String) -> String:
	return String(DataDB.get_row("boss_common_rules", "item", item).get(category, ""))


## "3 (HP 100→60 / 60→25 / 25→0%)" -> [0.6, 0.25], 2페이즈는 50%
static func _phase_thresholds(text: String, count: int) -> Array[float]:
	var out: Array[float] = []
	if count <= 1:
		return out
	var nums: Array[float] = []
	var re: RegEx = RegEx.create_from_string("→([0-9]+)")
	for m: RegExMatch in re.search_all(text):
		var v: float = float(m.get_string(1))
		if v > 0.0 and not nums.has(v):
			nums.append(v)
	if nums.size() >= count - 1:
		for i: int in count - 1:
			out.append(nums[i] / 100.0)
	else:
		for i: int in count - 1:
			out.append(1.0 - float(i + 1) / float(count))
	return out


func can_be_grabbed() -> bool:
	return false


# ---------------------------------------------------------------- 생각하기

func _think(delta: float) -> void:
	_fight_time += delta
	if _time_limit > 0.0 and not enraged and _fight_time >= _time_limit:
		enraged = true
		attack_power *= 1.5
		print("[Boss] 광폭화")
	for k: String in _pattern_cd.keys():
		_pattern_cd[k] = float(_pattern_cd[k]) - delta
	var speed: Array = _cfg["move_speed"]
	match state:
		State.APPROACH:
			if not ai_enabled:
				_velocity = Vector2.ZERO
				return
			var taunter: BeltActor = taunted_by()
			if taunter != null:
				target = taunter   # 팔라딘 도발
			elif target == null or target.is_dead:
				target = stage.nearest_ally(position)
			if target == null:
				_velocity = Vector2.ZERO
				return
			var goal: Vector2 = _goal_for(_pattern)
			var diff: Vector2 = goal - position
			_velocity = Vector2(signf(diff.x) * float(speed[0]) if absf(diff.x) > 6.0 else 0.0,
					signf(diff.y) * float(speed[1]) if absf(diff.y) > 4.0 else 0.0) * status.speed_mult()
			set_facing(signi(roundi(target.position.x - position.x)))
			if (absf(diff.x) <= 8.0 and absf(diff.y) <= 6.0) or _state_timer > 2.5:
				_begin_telegraph()
		State.WINDUP:
			_velocity = Vector2.ZERO
			if _state_timer >= _action_time:
				_execute()
		State.ATTACK:
			_velocity = _velocity.move_toward(Vector2.ZERO, 300.0 * delta) if String(_pattern.get("kind", "")) != "charge" else _velocity
			if _state_timer >= _action_time:
				_velocity = Vector2.ZERO
				z = 0.0
				_set_state(State.RECOVER)
		State.RECOVER:
			_velocity = Vector2.ZERO
			if _state_timer >= 0.7:
				_pick_pattern()
				_set_state(State.APPROACH)
		State.DOWN:
			_velocity = Vector2.ZERO
			z = 0.0
			if _state_timer >= _groggy_time:
				_sprite.rotation = 0.0
				_pick_pattern()
				_set_state(State.APPROACH)
		State.LOCKED:
			_velocity = Vector2.ZERO
			if not status.is_locked():
				_set_state(State.APPROACH)
		State.HURT:
			_set_state(State.APPROACH)
		State.DEAD:
			_velocity = Vector2.ZERO
			if _state_timer >= 1.5:
				died.emit(self)


func _goal_for(p: Dictionary) -> Vector2:
	var t: Vector2 = target.position
	match String(p.get("kind", "")):
		"combo":
			return Vector2(t.x - 40.0 * _side_to(t), t.y)
		"breath", "charge":
			return Vector2(t.x - 150.0 * _side_to(t), t.y)
		"volley":
			# 원거리 패턴 (2026-12-06): 닿는 거리면 걸어가지 않고 줄만 맞춰 제자리에서 (뒷줄 원거리 아군을 노림)
			var reach: float = float(DataDB.get_tuning().get("boss_bands", {}).get("ranged_fire_from", 0))
			if reach > 0.0 and absf(t.x - position.x) <= reach:
				return Vector2(position.x, t.y)
			return Vector2(t.x - 150.0 * _side_to(t), t.y)
		_:
			return position   # 제자리에서 써도 되는 패턴


func _side_to(t: Vector2) -> float:
	return 1.0 if t.x >= position.x else -1.0


## 아군이 서 있는 거리 띠 (보스 몸 가장자리부터, tuning boss_bands.zone)
func _allies_by_band() -> Dictionary:
	var zone: Dictionary = DataDB.get_tuning().get("boss_bands", {}).get("zone", {})
	var out: Dictionary = {"melee": [], "mid": [], "ranged": []}
	if stage == null:
		return out
	for a: Player in stage.allies():
		if a.is_dead:
			continue
		var gap: float = absf(a.position.x - position.x) - body_half()
		var b: String = "melee" if gap <= float(zone.get("melee", 50)) else ("mid" if gap <= float(zone.get("mid", 140)) else "ranged")
		(out[b] as Array).append(a)
	return out


func _band_of(p: Dictionary) -> String:
	return String(DataDB.get_tuning().get("boss_bands", {}).get("kind_band", {}).get(String(p.get("kind", "")), ""))


## 패턴의 거리 띠에 맞춰 노릴 아군: 근거리 = 가장 가까운, 중거리 = 중거리 띠에서 가장 가까운, 원거리 = 가장 먼 (뒷줄)
func _target_for_band(band: String, by_band: Dictionary) -> void:
	var taunter: BeltActor = taunted_by()
	if taunter != null:
		target = taunter
		return
	var pool: Array = []
	match band:
		"mid":
			pool = by_band["mid"]
		"ranged":
			pool = (by_band["ranged"] as Array) + (by_band["mid"] as Array)
	if pool.is_empty():
		target = stage.nearest_ally(position) if stage != null else null
		return
	var best: Player = null
	for a: Player in pool:
		var d: float = absf(a.position.x - position.x)
		if best == null or (d > absf(best.position.x - position.x) if band == "ranged" else d < absf(best.position.x - position.x)):
			best = a
	target = best


func _pick_pattern() -> void:
	var list: Array = _bcfg["phases"][mini(phase, _bcfg["phases"].size() - 1)]
	var total: float = 0.0
	var options: Array = []
	var weights: Array[float] = []
	# 2026-12-06 거리 띠: 그 띠에 아군이 있는 패턴을 더 자주 (tuning boss_bands)
	var bb: Dictionary = DataDB.get_tuning().get("boss_bands", {})
	var by_band: Dictionary = _allies_by_band()
	for p: Dictionary in list:
		if float(_pattern_cd.get(_key(p), 0.0)) > 0.0:
			continue
		if p.has("if_flag") and GameState.get_flag(String(p["if_flag"][0])) != String(p["if_flag"][1]):
			continue
		if _sealed.has(String(p.get("kind", ""))):
			continue   # 부위 파괴로 봉인된 패턴
		var w: float = float(p.get("weight", 1))
		var band: String = _band_of(p)
		if not bb.is_empty() and band != "":
			w *= float(bb.get("match_weight", 1.0)) if not (by_band[band] as Array).is_empty() else float(bb.get("miss_weight", 1.0))
		options.append(p)
		weights.append(w)
		total += w
	_pattern = list[0]
	var roll: float = randf() * total
	for i: int in options.size():
		roll -= weights[i]
		if roll <= 0.0:
			_pattern = options[i]
			break
	if not bb.is_empty():
		_target_for_band(_band_of(_pattern), by_band)


func _key(p: Dictionary) -> String:
	return "%s_%s" % [p.get("kind", ""), p.get("monster", "")]


func _telegraph_time() -> float:
	return randf_range(_telegraph_range.x, _telegraph_range.y)


# ---------------------------------------------------------------- 예고 → 실행

func _begin_telegraph() -> void:
	var p: Dictionary = _pattern
	var kind: String = p.get("kind", "")
	_action_time = _telegraph_time()
	_set_state(State.WINDUP)
	AudioBus.sfx("boss_warn")   # 공격 예고 소리 (기획서 6-1 '바닥 표시 + 포효')
	var red: Color = Color(1, 0.25, 0.2)
	_windup_fx(p, kind)
	_show_skill_name(p, kind)
	match kind:
		"combo":
			var r: Array = p["rect"]
			_tele_rect(Rect2(float(r[0]) * facing if facing > 0 else -float(r[0]) - float(r[2]), -float(depth_tolerance) * 1.5,
					float(r[2]), depth_tolerance * 3.0))
		"charge":
			var len: float = float(p["distance"])
			_tele_rect(Rect2(0.0 if facing > 0 else -len, -float(p["width"]), len, float(p["width"]) * 2.0))
		"breath":
			var blen: float = float(p["length"])
			_tele_rect(Rect2(20.0 if facing > 0 else -20.0 - blen, -float(p["width"]), blen, float(p["width"]) * 2.0), Color.html(p.get("color", "ff4030")))
		"circle":
			stage.spawn_fx({"kind": "telegraph", "pos": position, "radius": float(p["radius"]), "color": red, "life": _action_time})
		"hazard":
			_dive_targets = _hazard_spots(p)
			for spot: Vector2 in _dive_targets:
				stage.spawn_fx({"kind": "telegraph", "pos": spot, "radius": float(p["radius"]), "color": Color.html(p.get("color", "ff4030")), "life": _action_time})
		"volley":
			var pts: PackedVector2Array = []
			var spread: float = deg_to_rad(float(p["spread_deg"]))
			for a: float in [-spread / 2.0, spread / 2.0]:
				pts = PackedVector2Array([position + Vector2(0, -30), position + Vector2(cos(a) * 160.0 * facing, sin(a) * 60.0 - 30.0)])
				stage.spawn_fx({"kind": "trail", "pos": Vector2.ZERO, "points": pts, "color": Color(red, 0.6), "life": _action_time})
		"dive":
			# 날아오름 → 내려찍을 자리를 보여 줌
			z = 160.0
			set_invulnerable(_action_time + 0.2)
			_dive_targets = []
			for i: int in int(p.get("repeat", 1)):
				var a: Player = stage.allies().pick_random() if not stage.allies().is_empty() else null
				if a != null:
					_dive_targets.append(a.position)
			if not _dive_targets.is_empty():
				stage.spawn_fx({"kind": "telegraph", "pos": _dive_targets[0], "radius": float(p["radius"]), "color": red, "life": _action_time})
		"summon":
			_action_time = 0.6
			stage.spawn_fx({"kind": "ring", "pos": position, "radius": 60.0, "color": Color(1, 0.9, 0.5), "life": 0.6})
			stage.add_shake(2.0)


func _tele_rect(local: Rect2, color: Color = Color(1, 0.25, 0.2)) -> void:
	stage.spawn_fx({"kind": "tele_rect", "pos": position, "rect": local, "color": color, "life": _action_time})


func _hazard_spots(p: Dictionary) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var count: int = int(p.get("count", 1))
	if String(p.get("placement", "targets")) == "corners":
		var c: Vector2 = stage.screen_center()
		var corners: Array[Vector2] = [Vector2(c.x - 250, stage.band.x + 8), Vector2(c.x + 250, stage.band.x + 8),
				Vector2(c.x - 250, stage.band.y - 8), Vector2(c.x + 250, stage.band.y - 8), Vector2(c.x, stage.band.y - 8)]
		for i: int in mini(count, corners.size()):
			spots.append(corners[i])
	else:
		var allies: Array[Player] = stage.allies()
		for i: int in count:
			if allies.is_empty():
				break
			spots.append(allies[i % allies.size()].position + Vector2(randf_range(-20, 20), randf_range(-8, 8)))
	return spots


func _execute() -> void:
	var p: Dictionary = _pattern
	var kind: String = p.get("kind", "")
	_pattern_cd[_key(p)] = float(p.get("cooldown", 0.0))
	_set_state(State.ATTACK)
	var opts: Dictionary = {"knockback": 90.0 * facing, "knockdown": p.get("knockdown", false), "stagger": 50.0,
			"status": p.get("status", [])}
	match kind:
		"combo":
			var hits: int = int(p["hits"])
			var interval: float = float(p["interval"])
			_action_time = hits * interval + 0.2
			for i: int in hits:
				stage.schedule(i * interval, func() -> void:
					if is_dead:
						return
					var r: Array = p["rect"]
					position.x += 6.0 * facing
					stage.spawn_fx({"kind": "slash", "pos": position + Vector2(30 * facing, 0), "radius": float(r[2]) * 0.6, "color": Color(1, 0.9, 0.8), "facing": facing, "life": 0.18})
					_hit_fx(position + Vector2((float(r[0]) + float(r[2]) * 0.5) * facing, -2.0), float(r[2]) * 0.5, false)
					for a: Player in stage.allies():
						var dx: float = (a.position.x - position.x) * facing
						if dx >= -10.0 and dx <= float(r[0]) + float(r[2]) and absf(a.position.y - position.y) <= depth_tolerance * 1.5:
							stage.enemy_attack(self, a, float(p["coef"]), opts))
		"charge":
			_action_time = float(p["distance"]) / float(p["speed"])
			_velocity = Vector2(float(p["speed"]) * facing, 0)
			var hit_list: Array = []
			var steps: int = 8
			for i: int in steps:
				stage.schedule(_action_time * float(i + 1) / steps, func() -> void:
					for a: Player in stage.allies():
						if hit_list.has(a):
							continue
						if absf(a.position.x - position.x) < 40.0 and absf(a.position.y - position.y) <= float(p["width"]):
							hit_list.append(a)
							stage.enemy_attack(self, a, float(p["coef"]), opts))
		"breath":
			var ticks: int = int(p["ticks"])
			var dur: float = float(p["duration"])
			var reps: int = int(p.get("repeat", 1))
			_action_time = dur * reps + 0.2
			var col: Color = Color.html(p.get("color", "80e060"))
			for r: int in reps:
				stage.spawn_fx({"kind": "tele_rect", "pos": position, "rect": Rect2(20.0 if facing > 0 else -20.0 - float(p["length"]),
						-float(p["width"]), float(p["length"]), float(p["width"]) * 2.0), "color": col, "life": dur, "solid": true})
				# 상태이상(독·빙결)은 브레스 한 번에 한 사람당 한 번만 (틱마다 걸면 한 번에 독 5중첩 → 7.5%/초로 순식간에 전멸)
				var statused: Array = []
				for i: int in ticks:
					stage.schedule(r * dur + dur * float(i) / ticks, func() -> void:
						if is_dead:
							return
						for a: Player in stage.allies():
							var dx: float = (a.position.x - position.x) * facing
							if dx >= 10.0 and dx <= float(p["length"]) + 20.0 and absf(a.position.y - position.y) <= float(p["width"]):
								var st: Array = [] if statused.has(a) else p.get("status", [])
								statused.append(a)
								stage.enemy_attack(self, a, float(p["coef"]), {"knockback": 0.0, "stagger": 15.0, "status": st}))
		"circle":
			_action_time = 0.4
			stage.spawn_fx({"kind": "ring", "pos": position, "radius": float(p["radius"]), "color": Color(1, 0.8, 0.5), "life": 0.35})
			stage.add_shake(4.0)
			for a: Player in stage.allies():
				if stage.in_ellipse(a.position, position, float(p["radius"])):
					var o: Dictionary = opts.duplicate()
					o["knockback"] = 120.0 * signf(a.position.x - position.x)
					stage.enemy_attack(self, a, float(p["coef"]), o)
		"hazard":
			_action_time = 0.4
			for spot: Vector2 in _dive_targets:
				stage.spawn_hazard(self, spot, p)
		"volley":
			_action_time = 0.5
			var count: int = int(p["count"])
			var spread: float = deg_to_rad(float(p["spread_deg"]))
			for i: int in count:
				var a: float = -spread / 2.0 + spread * float(i) / float(maxi(count - 1, 1))
				stage.spawn_projectile({"shooter": self, "team": "enemy", "pos": position + Vector2(20 * facing, 0),
						"velocity": Vector2(cos(a) * float(p["speed"]) * facing, sin(a) * float(p["speed"]) * 0.5),
						"radius": 8.0, "life": 1.6, "shape": p.get("shape", "knife"), "color": Color.html(p.get("color", "ffffff")),
						"hit": {"coef": float(p["coef"]), "status": p.get("status", []), "knockback": 30.0 * facing, "stagger": 20.0}})
		"dive":
			var reps: int = _dive_targets.size()
			_action_time = 0.35 * reps + 0.3
			for i: int in reps:
				var spot: Vector2 = _dive_targets[i]
				stage.schedule(0.35 * i, func() -> void:
					if is_dead:
						return
					position = spot
					z = 0.0
					stage.spawn_fx({"kind": "ring", "pos": spot, "radius": float(p["radius"]), "color": Color(1, 0.7, 0.9), "life": 0.3})
					_hit_fx(spot, float(p["radius"]), true)
					stage.add_shake(4.0)
					for a: Player in stage.allies():
						if stage.in_ellipse(a.position, spot, float(p["radius"])):
							stage.enemy_attack(self, a, float(p["coef"]), opts)
					# 다음 내려찍기 자리 예고
					if i + 1 < reps:
						z = 120.0
						stage.spawn_fx({"kind": "telegraph", "pos": _dive_targets[i + 1], "radius": float(p["radius"]), "color": Color(1, 0.25, 0.2), "life": 0.35}))
		"summon":
			_action_time = 0.3
			stage.summon_monsters(self, String(p["monster"]), int(p["count"]), String(p.get("extra_monster", "")))
	_attack_fx(p, kind)   # 연출은 _action_time이 정해진 뒤에


# ---------------------------------------------------------------- 맞았을 때

func receive_hit(hit: Dictionary) -> void:
	if state == State.INACTIVE or is_dead or is_invulnerable():
		return
	var dmg: int = int(hit["damage"])
	if shield_active and not hit.get("ignore_shield", false):
		dmg = maxi(1, roundi(float(dmg) * float(DifficultyRules.cfg().get("shield_damage_mult", 0.25))))
		hit["damage"] = dmg
		if randf() < 0.25:
			stage.spawn_fx({"kind": "ring", "pos": position + Vector2(0, -40), "radius": 50.0, "color": Color(0.6, 0.8, 1, 0.8), "life": 0.25})
	hp = maxi(0, hp - dmg)
	if hit.has("part_break"):
		_instant_part_break(hit["part_break"])
	_damage_parts(hit, dmg)
	_flash = 0.08
	if _cfg.has("regen") and String(hit.get("element", "physical")) == String(_cfg["regen"].get("block_element", "fire")):
		_regen_block_until = clock + float(_cfg["regen"].get("block_time", 4.0))
	# 그로기 게이지 (다운 중에는 안 쌓임)
	if state != State.DOWN:
		groggy += float(hit.get("stagger", 20.0))
		if groggy >= groggy_max:
			groggy = 0.0
			_interrupt()
			z = 0.0
			_set_state(State.DOWN)
			stage.spawn_fx({"kind": "burst", "pos": position, "radius": 40.0, "color": Color(1, 1, 0.6), "life": 0.5})
			print("[Boss] 그로기 다운 %.0f초" % _groggy_time)
	if hp <= 0:
		is_dead = true
		_interrupt()
		status.clear_all()
		_set_state(State.DEAD)
		_sprite.rotation = 0.0
		stage.add_shake(6.0)
		print("[Boss] %s 쓰러짐" % boss_id)
		return
	# 페이즈 전환
	if phase < _thresholds.size() and float(hp) / float(max_hp) <= _thresholds[phase]:
		phase += 1
		_interrupt()
		set_invulnerable(1.0)
		z = 0.0
		_set_state(State.RECOVER)
		_state_timer = -0.6
		stage.spawn_fx({"kind": "ring", "pos": position, "radius": 120.0, "color": Color(1, 0.4, 0.3), "life": 0.6})
		stage.add_shake(6.0)
		phase_changed.emit(phase)
		AudioBus.sfx("boss_phase")
		if phase == 1 and _rage_on() and not raging:
			_enter_rage()
		print("[Boss] 페이즈 %d" % (phase + 1))


## 화상·독 지속 피해 (최대 HP %): 보스는 tuning status.boss_dot_mult만큼만 받고,
## receive_hit을 거쳐 방어막·페이즈 전환·쓰러짐이 평소 공격과 같게 처리됨 (7-13)
func _on_dot(amount: int, _kind: String) -> void:
	if is_dead or state == State.INACTIVE:
		return
	var dmg: int = maxi(1, roundi(float(amount) * float(DataDB.get_tuning()["status"].get("boss_dot_mult", 1.0))))
	var hit: Dictionary = {"damage": dmg, "stagger": 0.0}
	receive_hit(hit)
	stage.show_number(self, int(hit["damage"]), "dot")


## 부위에 피해 쌓기: back = 등 뒤에서 친 공격, air = 점프 공격(공중)이나 스킬
## 스킬로 깎는 양은 부위의 skill_mult배 (7-19: 날개가 스킬만으로 싸움 시작 10초 만에 부서져서 0.4).
## 한 공격은 한 부위만 깎음: 맞는 부위가 여럿이면 가장 많이 깎이는 쪽 (등 뒤 스킬은 날개 40%보다 꼬리 100%)
func _damage_parts(hit: Dictionary, dmg: int) -> void:
	var attacker: BeltActor = hit.get("attacker", null) as BeltActor
	if attacker == null or parts.is_empty() or is_dead:
		return
	var behind: bool = (attacker.position.x - position.x) * float(facing) < 0.0
	var air: bool = attacker.z > 4.0 or String(hit.get("skill", "")) != ""
	var by_skill: bool = String(hit.get("skill", "")) != "" and attacker.z <= 4.0
	var best: Dictionary = {}
	var best_rate: float = 0.0
	for pt: Dictionary in parts:
		if pt["broken"]:
			continue
		if (pt["rule"] == "back" and behind) or (pt["rule"] == "air" and air):
			var rate: float = float(pt.get("skill_mult", 1.0)) if by_skill and pt["rule"] == "air" else 1.0
			if rate > best_rate:
				best = pt
				best_rate = rate
	if best.is_empty():
		return
	best["hp"] = float(best["hp"]) - float(dmg) * best_rate * float(hit.get("part_mult", 1.0))   # 드워프 부위 파괴 (class_roles)
	if float(best["hp"]) <= 0.0:
		_break_part(best)


## 대지 분쇄 (전직기획 4-4): 안 부서진 부위 1곳을 바로 부숨. 드래곤은 그 부위 최대 HP의 dragon_ratio만 깎음
func _instant_part_break(cfg: Dictionary) -> void:
	for pt: Dictionary in parts:
		if pt["broken"]:
			continue
		if category == "dragon":
			pt["hp"] = float(pt["hp"]) - float(pt["max_hp"]) * float(cfg.get("dragon_ratio", 0.5))
			if float(pt["hp"]) <= 0.0:
				_break_part(pt)
		else:
			_break_part(pt)
		return


func _break_part(pt: Dictionary) -> void:
	pt["broken"] = true
	pt["hp"] = 0.0
	if String(pt["seals"]) != "":
		_sealed[String(pt["seals"])] = true
	if state != State.DOWN:
		groggy = minf(groggy_max - 1.0, groggy + groggy_max * 0.5)
	if String(_pattern.get("kind", "")) == String(pt["seals"]) and state == State.APPROACH:
		_pick_pattern()
	stage.spawn_fx({"kind": "burst", "pos": position + Vector2(0, -50), "radius": 50.0, "color": Color(1, 0.9, 0.5), "life": 0.5})
	stage.add_shake(5.0)
	stage.on_part_broken(self, pt)
	print("[Boss] 부위 파괴: %s → %s 봉인 (%.0f초, HP %d%%)" % [pt["id"], pt["seals"], _fight_time, roundi(100.0 * float(hp) / float(max_hp))])


func parts_text() -> String:
	var out: PackedStringArray = []
	for pt: Dictionary in parts:
		var name: String = TranslationServer.translate("PART_" + String(pt["id"]).to_upper())
		out.append(name + (" ✓" if pt["broken"] else " %d%%" % ceili(100.0 * float(pt["hp"]) / maxf(1.0, float(pt["max_hp"])))))
	return "  ".join(out)


func _animate(delta: float) -> void:
	super._animate(delta)
	if _rig.active:
		var mode: String = "idle"
		match state:
			State.WINDUP:
				mode = "windup"
			State.ATTACK:
				mode = "attack"
			State.DOWN, State.DEAD:
				mode = "down"
		_rig.update(delta, mode, String(_pattern.get("kind", "")), _state_timer, float(_pattern.get("interval", 0.0)))
	if raging and not is_dead:
		if _flash <= 0.0:   # 분노: 붉게 (번쩍임 중에는 흰색 그대로)
			_sprite.modulate = _sprite.modulate * Color.html(String(_rage_cfg().get("tint", "ffc0b0")))
		_ember_t -= delta
		if _ember_t <= 0.0:   # 몸에서 불똥이 튐
			_ember_t = float(_rage_cfg().get("ember_every", 0.2))
			var hb: Array = _bcfg["hurtbox"]
			var at: Vector2 = position + Vector2(randf_range(-0.45, 0.45) * float(hb[0]), -randf_range(0.1, 0.9) * float(hb[1])) * _scale
			stage.spawn_fx({"kind": "burst", "pos": at, "radius": randf_range(3.0, 6.0),
					"color": Color.html(String(_rage_cfg().get("glow_color", "ff5020"))).lightened(randf() * 0.4), "life": 0.35})
	if state == State.DEAD:
		visible = int(_state_timer * 10.0) % 2 == 0 if _state_timer > 0.6 else true
	if state == State.DOWN:
		_sprite.position.y = 4.0


# ---------------------------------------------------------------- 스킬 연출 (2026-12-06, 판정은 그대로)

## 브레스·포효가 나오는 자리 (월드 좌표)
func _mouth() -> Vector2:
	return position + (_rig.mouth_local(facing) if _rig.active else Vector2(30.0 * facing, -60.0 * _scale))


func _skill_color(p: Dictionary, fallback: String) -> Color:
	return Color.html(String(p.get("color", fallback)))


## 스킬 이름을 화면에 (tuning boss_skill_names.categories의 보스만, 직업 스킬 이름처럼)
func _show_skill_name(p: Dictionary, kind: String) -> void:
	var cfg: Dictionary = DataDB.get_tuning().get("boss_skill_names", {})
	if not category in cfg.get("categories", []) or kind == "":
		return
	var key: String = String(_bcfg.get("skill_names", {}).get(kind, "BSK_KIND_" + kind.to_upper()))
	stage.boss_skill_popup(tr(key), _skill_color(p, "ffd070"), float(cfg.get("show_seconds", 1.6)), raging)


## 예고 때: 힘 모으기·포효
func _windup_fx(p: Dictionary, kind: String) -> void:
	match kind:
		"breath":
			stage.spawn_fx({"kind": "gather", "pos": _mouth(), "radius": 34.0, "color": _skill_color(p, "ff8040"), "count": 14, "life": _action_time})
		"circle", "summon":
			stage.spawn_fx({"kind": "roar", "pos": _mouth(), "radius": 46.0, "color": Color(1, 0.95, 0.85), "facing": facing, "life": minf(_action_time, 0.9)})
		"volley", "hazard":
			stage.spawn_fx({"kind": "gather", "pos": _mouth(), "radius": 24.0, "color": _skill_color(p, "c0a0ff"), "count": 10, "life": _action_time})
		"charge":
			stage.spawn_fx({"kind": "dust", "pos": position, "radius": 22.0, "color": Color(0.8, 0.75, 0.7), "count": 6, "life": 0.5})


## 실행 순간: 브레스 줄기·섬광·바닥 충격
func _attack_fx(p: Dictionary, kind: String) -> void:
	match kind:
		"breath":
			var dur: float = float(p["duration"]) * int(p.get("repeat", 1))
			var m: Vector2 = _mouth()
			var end: Vector2 = Vector2(position.x + (float(p["length"]) + 20.0) * facing, position.y)
			stage.spawn_fx({"kind": "breath_stream", "pos": Vector2.ZERO, "points": PackedVector2Array([m, end]),
					"radius": float(p["width"]), "color": _skill_color(p, "80e060"), "count": 42, "life": dur, "width": 1.0})
			stage.spawn_fx({"kind": "flash", "pos": m, "radius": 18.0, "color": _skill_color(p, "80e060"), "life": 0.25})
			stage.add_shake(2.0)
		"circle":
			_hit_fx(position, float(p["radius"]), true)
		"volley":
			stage.spawn_fx({"kind": "flash", "pos": _mouth(), "radius": 14.0, "color": _skill_color(p, "ffffff"), "life": 0.2})
		"hazard":
			for spot: Vector2 in _dive_targets:
				stage.spawn_fx({"kind": "flash", "pos": spot, "radius": float(p["radius"]) * 0.6, "color": _skill_color(p, "ff4030"), "life": 0.3})
		"charge":
			var dur2: float = _action_time
			for i: int in 5:
				stage.schedule(dur2 * float(i) / 5.0, func() -> void:
					if not is_dead:
						stage.spawn_fx({"kind": "dust", "pos": position, "radius": 18.0, "color": Color(0.8, 0.75, 0.7), "count": 5, "life": 0.45}))
		"summon":
			stage.spawn_fx({"kind": "gather", "pos": position + Vector2(0, -10), "radius": 50.0, "color": Color(1, 0.9, 0.5), "count": 12, "life": 0.45})


## 타격·착지 자리: 충격파(큰 것만)·균열·먼지
func _hit_fx(pos: Vector2, size: float, big: bool) -> void:
	if big:
		stage.spawn_fx({"kind": "shockwave", "pos": pos, "radius": size * 1.1, "color": Color(1, 0.92, 0.8), "count": 12, "life": 0.5})
		stage.spawn_fx({"kind": "crack", "pos": pos, "radius": size * 0.7, "color": Color(1, 0.7, 0.4), "count": 6, "life": 1.2})
	stage.spawn_fx({"kind": "dust", "pos": pos, "radius": size * 0.6, "color": Color(0.82, 0.78, 0.72), "count": 6 if big else 4, "life": 0.55})
