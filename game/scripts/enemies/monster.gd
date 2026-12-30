class_name Monster
extends BeltActor
## 일반 몬스터 (기획서 7장). 풀에 있는 같은 노드가 spawn(id) 할 때마다 다른 몬스터가 된다.
## 행동 유형(kind)은 tuning의 monster_defaults + monsters[번호]:
##   melee(근접 찌르기·내려치기) / ranged(거리 두고 투사체) / caster(순간이동 + 투사체) /
##   support(포자 장판) / pull(혀로 끌어당김) / spin(회전 공격 + 돌진)
## 특성: phys_taken_mult(물리 피해 감소), split(죽으면 분열), revive(재조립), guard_chance(가드),
##       hover(공중), poison_touch(맞으면 공격자 중독), knock_immune(밀림 저항), ignore_token(무리 공격)
## 섹터 2 특성: super_armor(약한 경직 무시), berserk(HP가 낮으면 빨라짐), buff(주변 몬 공격 강화),
##       stealth(반투명·뒤로 순간이동 기습), dormant(석상 대기), death_blast(자폭), regen(재생, 화염에 끊김),
##       front_guard(앞쪽 가드, 등 뒤·강공격에 약함), bomber(포물선 폭약)
## 몬스터 그림이 한 장뿐이라 움직임은 코드로 연출함 (통통 튀기, 몸 젖히기, 깜빡임).

enum State { INACTIVE, APPROACH, WINDUP, ATTACK, RECOVER, HURT, DOWN, LOCKED, GRABBED, THROWN, DEAD }

static var attackers: int = 0     # 지금 공격 중(예고 포함)인 몬스터 수

var state: State = State.INACTIVE
var target: BeltActor
var stage: FloorStage
var monster_id: String = ""
var element: String = "physical"
var weakness: String = ""
var attack_power: float = 0.0
var status: StatusEffects
var ai_enabled: bool = true      # 테스트용 허수아비는 false
var is_elite: bool = false
var is_boss: bool = false
var is_training: bool = false
var is_golden: bool = false   # 깜짝 보상: 황금 몬스터 (tuning surprise, 2026-12-09)
var slow_until: float = 0.0   # 타임 위버 시간 정지장 (보스): 이 시각(clock)까지 이동·공격이 slow_mult배 빠르기
var slow_mult: float = 1.0

var _cfg: Dictionary = {}
var _sprite: Sprite2D
var _hp_back: ColorRect
var _hp_fill: ColorRect
var _hurt_shape: CollisionShape2D
var _state_timer: float = 0.0
var _cooldown: float = 0.0
var _special_cd: float = 0.0
var _velocity: Vector2 = Vector2.ZERO
var _side: int = 1
var _holds_token: bool = false
var _hop: float = 0.0
var _flash: float = 0.0
var _thrower: Node2D = null
var _throw_hit: Dictionary = {}
var _throw_victims: Array = []
var _retarget: float = 0.0
var _revived: bool = false
var _reviving: bool = false
var _split_done: bool = false
var _scale: float = 1.0
var _art_scale: float = 1.0   # 고해상도 그림을 게임 크기로 줄이는 값 (HdArt)
var _anim_pos: Vector2 = Vector2.ZERO   # 그림이 따라가는 동작 위치 (부드럽게)
var _squash: Vector3 = Vector3(1, 1, 0)
var _squash_t: float = 0.0
var _buff_until: float = 0.0
var _buff_mult: float = 1.0
var _regen_block_until: float = 0.0
var _regen_carry: float = 0.0
var _revealed_until: float = 0.0
var _dormant: bool = false
var _blast_armed: bool = false
var _entered: bool = false
var _in_fight_line: bool = false   # 싸움 화면 오른쪽 선(stage.enemy_right_cap) 안으로 한 번 들어옴 (12-14)
var _mark_until: float = 0.0     # 팔라딘 심판의 낙인 (받는 피해 증가)
var _mark_mult: float = 1.0
var _taunt_until: float = 0.0    # 팔라딘 도발: 이때까지 _taunt_by만 노림
var _taunt_by: BeltActor = null


func setup(owner_stage: FloorStage) -> void:
	stage = owner_stage
	status = StatusEffects.new()
	status.dot_damage.connect(_on_dot)
	setup_body(Vector2(24, 50), LAYER_ENEMY_HURT, LAYER_PLAYER_HURT)
	_hurt_shape = hurtbox.get_child(0) as CollisionShape2D
	_sprite = Sprite2D.new()
	body.add_child(_sprite)
	body.move_child(_sprite, 0)
	_hp_back = ColorRect.new()
	_hp_back.color = Color(0.1, 0.05, 0.05, 0.85)
	_hp_back.size = Vector2(22, 3)
	body.add_child(_hp_back)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.9, 0.2, 0.2)
	_hp_fill.size = Vector2(20, 1)
	_hp_fill.position = Vector2(1, 1)
	_hp_back.add_child(_hp_fill)


## 몬스터 설정 = 기본값 + 번호별 값
static func config_for(id: String) -> Dictionary:
	var tuning: Dictionary = DataDB.get_tuning()
	var c: Dictionary = tuning["monster_defaults"].duplicate(true)
	c.merge(tuning["monsters"].get(id, {}), true)
	if not c.has("texture"):
		c["texture"] = "res://assets/monsters/mob_%03d.png" % int(id)
	return c


## opts = {elite, training, hp_mult}
func spawn(id: String, pos: Vector2, floor_num: int, opts: Dictionary = {}) -> void:
	monster_id = id
	_cfg = config_for(id)
	var row: Dictionary = DataDB.get_monster(id)
	element = row.get("element", "physical")
	weakness = row.get("weakness", "")
	is_elite = opts.get("elite", false)
	is_training = opts.get("training", false)
	is_golden = opts.get("golden", false)
	var elite_cfg: Dictionary = DataDB.get_tuning()["elite"]
	_scale = (float(elite_cfg["scale"]) if is_elite else 1.0) * float(_cfg.get("scale", 1.0))
	_apply_look(_cfg["texture"], _cfg["hurtbox"])
	position = pos
	var hp_mult: float = float(opts.get("hp_mult", 1.0)) * (float(elite_cfg["hp_mult"]) if is_elite else 1.0)
	if is_golden:
		hp_mult *= float(DataDB.get_tuning().get("surprise", {}).get("golden_hp_mult", 1.0))
	max_hp = roundi(Combat.monster_hp(float(_cfg["base_hp"]), floor_num) * Combat.difficulty_mult("monster_hp") * hp_mult
			* Combat.balance_hp_mult("elite" if is_elite else "monster", floor_num))   # 7-9 재조정 배율
	hp = max_hp
	attack_power = Combat.monster_attack(float(_cfg["base_attack"]), floor_num) * Combat.difficulty_mult("monster_attack")
	defense = float(_cfg["defense"])
	_reset_runtime()
	_set_state(State.APPROACH)


func _apply_look(texture_path: String, hurt: Array) -> void:
	_sprite.texture = stage.texture(HdArt.path(texture_path))
	var key: String = texture_path.trim_prefix("res://assets/").trim_suffix(".png")
	var info: Dictionary = HdArt.info(key) if HdArt.has(key) else stage.sprite_meta(key)
	_art_scale = 1.0 / HdArt.px(key)
	_sprite.texture_filter = HdArt.filter_for(key)
	var cell: float = float(info.get("cell", 96))
	var foot: Array = info.get("foot", [cell / 2.0, cell - 6.0])
	_sprite.offset = Vector2(cell / 2.0 - float(foot[0]), cell / 2.0 - float(foot[1]))
	_sprite.scale = Vector2(_scale, _scale) * _art_scale
	_sprite.position = Vector2.ZERO
	_anim_pos = Vector2.ZERO
	_squash_t = 0.0
	var size: Vector2 = Vector2(float(hurt[0]), float(hurt[1])) * _scale
	(_hurt_shape.shape as RectangleShape2D).size = size
	_hurt_shape.position = Vector2(0, -size.y / 2.0)
	_hp_back.position = Vector2(-11, -size.y - 8)
	_shadow_size = Vector2(maxf(13.0, size.x * 0.55), maxf(4.0, size.x * 0.15))


func _reset_runtime() -> void:
	is_dead = false
	z = float(_cfg.get("hover", 0.0))
	z_velocity = 0.0
	invulnerable_until = 0.0
	clock = 0.0
	status.clear_all()
	_velocity = Vector2.ZERO
	_cooldown = randf_range(0.3, 1.0)
	_special_cd = randf_range(1.0, 3.0)
	_revived = false
	_reviving = false
	_split_done = false
	_buff_until = 0.0
	_buff_mult = 1.0
	_regen_block_until = 0.0
	_regen_carry = 0.0
	_revealed_until = 0.0
	_dormant = _cfg.has("dormant")
	_blast_armed = false
	_entered = false
	_in_fight_line = false
	_mark_until = 0.0
	_mark_mult = 1.0
	_taunt_until = 0.0
	_taunt_by = null
	_sprite.rotation = 0.0
	_sprite.modulate = Color.WHITE
	_hp_back.visible = false
	_update_hp_bar()
	target = null
	_retarget = 0.0
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	hurtbox.set_deferred("monitorable", true)


func activate() -> void:
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT


func deactivate() -> void:
	_release_token()
	state = State.INACTIVE
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	if hurtbox:
		hurtbox.set_deferred("monitorable", false)
	if hitbox:
		close_hitbox()


func _set_state(s: State) -> void:
	state = s
	_state_timer = 0.0


func cfg(key: String, default: Variant = null) -> Variant:
	return _cfg.get(key, default)


## 거리 띠 (2026-12-06): melee 근거리 / mid 중거리 / ranged 원거리. tuning에 band가 없으면 keep_distance로
func band() -> String:
	if _cfg.has("band"):
		return String(_cfg["band"])
	var keep: float = float(_cfg.get("keep_distance", 0.0))
	if keep <= 0.0:
		return "melee"
	return "mid" if keep <= 100.0 else "ranged"


## 몸 반폭(px): 원거리 아군이 큰 보스 몸 밖에 서도록 거리에 더함
func body_half() -> float:
	return (_hurt_shape.shape as RectangleShape2D).size.x * 0.5


## 팔라딘 심판의 낙인: duration초 동안 받는 피해 ×mult (겹치면 큰 값, 시간은 새로)
func mark(mult: float, duration: float) -> void:
	_mark_mult = maxf(mult, _mark_mult if clock < _mark_until else 1.0)
	_mark_until = clock + duration


func mark_mult() -> float:
	return _mark_mult if clock < _mark_until else 1.0


## 팔라딘 도발: seconds초 동안 by만 노림
func taunt(by: BeltActor, seconds: float) -> void:
	_taunt_by = by
	_taunt_until = clock + seconds
	target = by
	_retarget = seconds


func taunted_by() -> BeltActor:
	if _taunt_by != null and clock < _taunt_until and not _taunt_by.is_dead:
		return _taunt_by
	return null


## 지금 공격력 (주술사 강화 포함)
func attack_value() -> float:
	return attack_power * (_buff_mult if clock < _buff_until else 1.0)


## 주술사 강화를 받음
func apply_buff(mult: float, duration: float) -> void:
	_buff_mult = mult
	_buff_until = clock + duration


## 광폭(오크 광전사): HP가 기준 아래면 예고·쿨타임이 빨라짐. 1 = 보통
func _tempo() -> float:
	if _cfg.has("berserk") and max_hp > 0:
		var b: Array = _cfg["berserk"]
		if float(hp) / float(max_hp) < float(b[0]):
			return float(b[1])
	return 1.0


func is_stealthed() -> bool:
	return _cfg.has("stealth") and clock >= _revealed_until and state in [State.APPROACH, State.WINDUP]


func _reveal() -> void:
	if _cfg.has("stealth"):
		_revealed_until = clock + float(_cfg["stealth"].get("reveal_time", 2.0))


## 둔화 (시간 정지장, 전직기획 4-5): mult배 빠르기로 seconds초. 이미 걸려 있으면 더 긴 쪽
func apply_slow(mult: float, seconds: float) -> void:
	if is_dead:
		return
	slow_mult = mult
	slow_until = maxf(slow_until, clock + seconds)


func is_slowed() -> bool:
	return clock < slow_until


func _physics_process(delta: float) -> void:
	if state == State.INACTIVE:
		return
	clock += delta
	var td: float = delta * slow_mult if clock < slow_until else delta   # 둔화: 행동 시간·이동만 느려짐 (지속 피해는 그대로)
	_state_timer += td
	_cooldown -= td
	_special_cd -= td
	_flash = maxf(0.0, _flash - delta)
	if state != State.DEAD:
		if status.update(delta, max_hp) and state in [State.APPROACH, State.WINDUP, State.RECOVER]:
			_interrupt()
			_set_state(State.HURT)
		if status.is_locked() and state in [State.APPROACH, State.WINDUP, State.ATTACK, State.RECOVER, State.HURT]:
			_interrupt()
			_set_state(State.LOCKED)
	if _cfg.has("regen") and not is_dead and hp > 0 and hp < max_hp and clock >= _regen_block_until:
		_regen_carry += float(_cfg["regen"]["per_sec"]) * float(max_hp) * delta
		if _regen_carry >= 1.0:
			hp = mini(max_hp, hp + int(_regen_carry))
			_regen_carry -= floorf(_regen_carry)
			_update_hp_bar()
	_think(td)
	position += _velocity * td
	if state != State.THROWN:
		position.y = clampf(position.y, stage.band.x, stage.band.y)
		# 한 번 화면에 들어온 몬스터는 화면 밖으로 나가지 않음 (화면 밖에서 맴돌면 아무도 못 때림)
		var sx: Vector2 = stage.screen_x_range()
		if not _entered and position.x >= sx.x and position.x <= sx.y:
			_entered = true
		if _entered and not is_boss:
			position.x = clampf(position.x, sx.x, sx.y)
		# 12-14 싸움 화면 오른쪽 1/5: 그 선(아군 끝 + 조금) 안으로 한 번 들어오면 다시 나가지 않음 (밀려나도). 들어오던 몬스터는 그대로 걸어 들어옴
		var cap: float = stage.enemy_right_cap()
		if position.x <= cap:
			_in_fight_line = true
		elif _in_fight_line:
			position.x = cap
		elif _entered or is_boss:   # 화면엔 들어왔는데 맞아서 선 밖에 묶임 → 선 쪽으로 끌려 들어옴 (근접이 닿게)
			position.x = maxf(cap, position.x - float(DataDB.get_tuning().get("battle_line", {}).get("enemy_pull_in", 90)) * td)
	update_body_height()
	_animate(delta)
	queue_redraw()


func _interrupt() -> void:
	_release_token()
	close_hitbox()


## 상태별 행동. 보스(Boss)는 이 함수를 덮어씀
func _think(delta: float) -> void:
	var speed: Array = _cfg["move_speed"]
	var mult: float = status.speed_mult()
	match state:
		State.APPROACH:
			if _dormant:
				_velocity = Vector2.ZERO
				var near: Player = stage.nearest_ally(position)
				if near != null and near.position.distance_to(position) <= float(_cfg["dormant"]["range"]):
					_wake()
			elif ai_enabled:
				_approach(delta, Vector2(float(speed[0]), float(speed[1])) * mult)
			else:
				_velocity = Vector2.ZERO
		State.WINDUP:
			_velocity = Vector2.ZERO
			if target != null:
				set_facing(signi(roundi(target.position.x - position.x)))
			if _state_timer >= float(_cfg["windup"]) / _tempo():
				_start_attack()
		State.ATTACK:
			_velocity = _velocity.move_toward(Vector2.ZERO, 900.0 * delta)
			for hit_target: BeltActor in collect_hits():
				stage.enemy_attack(self, hit_target, 1.0, {
					"knockback": 70.0 * facing, "knockdown": _cfg.get("knockdown", false),
					"stagger": float(_cfg.get("stagger", 20)), "status": _cfg.get("attack_status", [])})
			if _state_timer >= float(_cfg["attack_time"]):
				close_hitbox()
				_set_state(State.RECOVER)
		State.RECOVER:
			_velocity = Vector2.ZERO
			if _state_timer >= float(_cfg["recover"]):
				_release_token()
				var cd: Array = _cfg["attack_cooldown"]
				_cooldown = randf_range(float(cd[0]), float(cd[1])) / _tempo()
				_set_state(State.APPROACH)
		State.HURT:
			_velocity = _velocity.move_toward(Vector2.ZERO, 400.0 * delta)
			if _state_timer >= float(_cfg["hitstun"]):
				_set_state(State.APPROACH)
		State.LOCKED:
			_velocity = Vector2.ZERO
			if not status.is_locked():
				_set_state(State.APPROACH)
		State.GRABBED:
			_velocity = Vector2.ZERO
		State.THROWN:
			_fly_thrown(delta)
		State.DOWN, State.DEAD:
			_velocity = _velocity.move_toward(Vector2.ZERO, 250.0 * delta)
			z_velocity -= 900.0 * delta
			z = maxf(float(_cfg.get("hover", 0.0)) if state == State.DOWN and _state_timer > 0.5 else 0.0, z + z_velocity * delta)
			if state == State.DOWN and not _reviving and _state_timer >= float(_cfg["knockdown_time"]):
				_sprite.rotation = 0.0
				z = float(_cfg.get("hover", 0.0))
				_set_state(State.APPROACH)
			elif state == State.DEAD and _state_timer >= 0.9:
				_finish_death()


# ---------------------------------------------------------------- 다가가기·공격

func _approach(delta: float, speed: Vector2) -> void:
	_retarget -= delta
	var taunter: BeltActor = taunted_by()
	if taunter != null:
		target = taunter
	elif target == null or target.is_dead or _retarget <= 0.0:
		target = stage.nearest_ally(position)
		_retarget = 1.0
	if target == null:
		_velocity = Vector2.ZERO
		return
	var kind: String = _cfg.get("kind", "melee")
	set_facing(signi(roundi(target.position.x - position.x)))
	# 특수 행동 (쿨타임마다)
	if _special_cd <= 0.0:
		if kind == "support" and _cfg.has("spore"):
			_special_cd = float(_cfg["spore"]["cooldown"])
			var s: Dictionary = _cfg["spore"]
			stage.spawn_hazard(self, target.position, s)
		elif kind == "caster" and _cfg.has("teleport_every"):
			_special_cd = float(_cfg["teleport_every"])
			var es: int = int(DataDB.get_tuning().get("battle_line", {}).get("enemy_side", 0))
			var side: float = float(es) if es != 0 else (-1.0 if randf() < 0.5 else 1.0)   # 2026-12-06: 아군 앞(오른쪽)으로만
			stage.spawn_fx({"kind": "burst", "pos": position, "radius": 16.0, "color": Color(1, 0.5, 0.2), "life": 0.25})
			position = Vector2(target.position.x + side * float(_cfg.get("keep_distance", 100)), target.position.y + randf_range(-20, 20))
		elif _cfg.has("buff"):
			var bf: Dictionary = _cfg["buff"]
			_special_cd = float(bf["cooldown"])
			stage.spawn_fx({"kind": "ring", "pos": position, "radius": float(bf["radius"]), "color": Color.html(bf.get("color", "ff6060")), "life": 0.4})
			for other: Node2D in stage.enemies():
				if other != self and stage.in_ellipse(other.position, position, float(bf["radius"])):
					(other as Monster).apply_buff(float(bf["attack_mult"]), float(bf["duration"]))
		elif _cfg.has("stealth") and _cfg["stealth"].get("backstab", false) and is_stealthed():
			# 암살자: 은신한 채 목표의 등 뒤로 순간이동
			_special_cd = float(_cfg["stealth"].get("cooldown", 6.0))
			var back: float = -float(target.facing)
			position = Vector2(target.position.x + back * float(_cfg["attack_range"]), target.position.y)
			_side = int(back)
			stage.spawn_fx({"kind": "burst", "pos": position, "radius": 12.0, "color": Color(0.5, 0.5, 0.7), "life": 0.2})
	var keep: float = float(_cfg.get("keep_distance", 0.0))
	var range_x: float = keep if keep > 0.0 else float(_cfg["attack_range"])
	# 2026-12-06 전투 줄: 몬스터는 늘 아군 오른쪽(enemy_side)에서 (암살자 등 뒤 기습 중이면 그쪽 그대로)
	var enemy_side: int = int(DataDB.get_tuning().get("battle_line", {}).get("enemy_side", 0))
	var backstab: bool = _cfg.has("stealth") and bool(_cfg["stealth"].get("backstab", false)) and _side != enemy_side 			and absf(target.position.x - position.x) <= range_x * 3.0
	if enemy_side != 0 and not backstab:
		_side = enemy_side
	elif absf(target.position.x - position.x) > range_x * 3.0:
		_side = 1 if position.x > target.position.x else -1
	var goal: Vector2 = Vector2(target.position.x + range_x * _side, target.position.y)
	# 서 있을 자리가 화면 밖이면 반대편으로 (화면 끝에 붙은 상대를 원거리 몬이 화면 밖에서 쏘지 않게).
	# 전투 줄이 정해져 있으면 반대편으로 돌지 않고 화면 안으로만 당김
	var sx: Vector2 = stage.screen_x_range()
	if enemy_side != 0 and not backstab:
		goal.x = clampf(goal.x, sx.x, minf(sx.y, stage.enemy_right_cap()))   # 12-14 싸움 화면 오른쪽 1/5 선 안으로
	elif goal.x < sx.x or goal.x > sx.y:
		var other: float = target.position.x - range_x * _side
		if other >= sx.x and other <= sx.y:
			_side = -_side
			goal.x = other
		else:
			goal.x = clampf(goal.x, sx.x, sx.y)
	var diff: Vector2 = goal - position
	var dir: Vector2 = Vector2(signf(diff.x) if absf(diff.x) > 3.0 else 0.0, signf(diff.y) if absf(diff.y) > 2.0 else 0.0)
	var ignore_token: bool = _cfg.get("ignore_token", false) or keep > 0.0
	var can_attack: bool = _cooldown <= 0.0 and (ignore_token or _holds_token or attackers < int(_cfg["max_attackers"]))
	if not can_attack and keep <= 0.0 and absf(diff.x) < 24.0:
		dir.x = signf(position.x - target.position.x)
	_velocity = Vector2(dir.x * speed.x, dir.y * speed.y)
	var lined_up: bool = absf(target.position.y - position.y) <= depth_tolerance * (2.5 if _cfg.get("diagonal", false) else 0.5)
	if can_attack and absf(diff.x) <= (40.0 if keep > 0.0 else 6.0) and lined_up:
		if not ignore_token and not _holds_token:
			_holds_token = true
			attackers += 1
		_set_state(State.WINDUP)


func _start_attack() -> void:
	_reveal()
	var kind: String = _cfg.get("kind", "melee")
	match kind:
		"ranged", "caster":
			var p: Dictionary = _cfg["projectile"]
			var dir: Vector2 = Vector2(facing, 0)
			if target != null and _cfg.get("diagonal", false):
				dir = (target.position - position).normalized()
			stage.spawn_projectile({"shooter": self, "team": "enemy", "pos": position + Vector2(12 * facing, 0),
					"velocity": dir * float(p["speed"]), "radius": float(p.get("radius", 8)), "life": float(p.get("life", 1.4)),
					"shape": p.get("shape", "orb"), "color": Color.html(p.get("color", "ffffff")),
					"hit": {"coef": 1.0, "status": p.get("status", []), "knockback": 40.0 * facing, "stagger": 15.0}})
			_set_state(State.RECOVER)
		"pull":
			# 혀: 앞쪽 일직선 위 가장 가까운 아군을 끌어당김
			var best: Player = null
			for a: Player in stage.allies():
				var dx: float = (a.position.x - position.x) * facing
				if dx > 0.0 and dx <= float(_cfg["pull_range"]) and absf(a.position.y - position.y) <= depth_tolerance * 1.5:
					if best == null or dx < (best.position.x - position.x) * facing:
						best = a
			stage.spawn_fx({"kind": "trail", "pos": Vector2.ZERO, "points": PackedVector2Array([position + Vector2(0, -16),
					position + Vector2(float(_cfg["pull_range"]) * facing, -16)]), "color": Color(0.9, 0.4, 0.5), "life": 0.2})
			if best != null and not best.is_invulnerable():
				best.position.x = position.x + 24.0 * facing
				stage.enemy_attack(self, best, 1.0, {"knockback": 0.0, "stagger": 30.0, "status": _cfg.get("attack_status", [])})
			_set_state(State.RECOVER)
		"bomber":
			# 폭약통: 목표 자리에 예고를 띄우고 날아간 뒤 범위 폭발
			var lob: Dictionary = _cfg["lob"]
			var spot: Vector2 = target.position if target != null else position + Vector2(100 * facing, 0)
			var radius: float = float(lob["radius"])
			var flight: float = float(lob["flight"])
			var col: Color = Color.html(lob.get("color", "ff9040"))
			stage.spawn_fx({"kind": "telegraph", "pos": spot, "radius": radius, "color": Color(1, 0.4, 0.2), "life": flight})
			stage.spawn_fx({"kind": "trail", "pos": Vector2.ZERO, "points": PackedVector2Array([position + Vector2(0, -30),
					(position + spot) / 2.0 + Vector2(0, -80), spot]), "color": Color(col, 0.5), "life": flight})
			stage.schedule(flight, func() -> void:
				if state == State.INACTIVE:
					return
				stage.spawn_fx({"kind": "burst", "pos": spot, "radius": radius, "color": col, "life": 0.3})
				stage.add_shake(2.0)
				AudioBus.sfx("explosion")
				for a: Player in stage.allies():
					if stage.in_ellipse(a.position, spot, radius):
						stage.enemy_attack(self, a, float(lob["coef"]), {"knockback": 80.0 * signf(a.position.x - spot.x),
								"knockdown": lob.get("knockdown", true), "stagger": 40.0, "status": lob.get("status", [])}))
			_set_state(State.RECOVER)
		"spin":
			stage.spawn_fx({"kind": "ring", "pos": position, "radius": float(_cfg["spin_radius"]), "color": Color(1, 0.9, 0.5), "life": 0.3})
			for a: Player in stage.allies():
				if stage.in_ellipse(a.position, position, float(_cfg["spin_radius"])):
					stage.enemy_attack(self, a, 1.0, {"knockback": 90.0 * signf(a.position.x - position.x), "stagger": 30.0})
			_velocity = Vector2(float(_cfg["lunge"]) * 10.0 * facing, 0)
			_set_state(State.RECOVER)
		_:
			_set_state(State.ATTACK)
			_velocity = Vector2(float(_cfg["lunge"]) * 10.0 * facing, 0)
			open_hitbox(_scaled_rect(_cfg["hitbox"]))


func _scaled_rect(r: Array) -> Array:
	return [float(r[0]) * _scale, float(r[1]) * _scale, float(r[2]) * _scale, float(r[3]) * _scale]


func _release_token() -> void:
	if _holds_token:
		_holds_token = false
		attackers = maxi(0, attackers - 1)


# ---------------------------------------------------------------- 맞았을 때

## hit = {damage, crit, element, knockback, knockdown, launch, stagger, from_x, attacker}
func receive_hit(hit: Dictionary) -> void:
	if state == State.INACTIVE or is_dead:
		return
	if is_invulnerable() and state != State.THROWN:
		return
	var dmg: int = int(hit["damage"])
	if hit.get("element", "physical") == "physical" and _cfg.has("phys_taken_mult"):
		dmg = roundi(dmg * float(_cfg["phys_taken_mult"]))
	var heavy: bool = hit.get("knockdown", false) or float(hit.get("stagger", 0.0)) >= 40.0
	# 석상(가고일): 깨어나기 전에는 잘 안 들어감, 맞으면 깨어남
	if _dormant:
		dmg = roundi(dmg * float(_cfg["dormant"]["taken_mult"]))
		_wake()
	# 재생(트롤): 화염에 맞으면 잠시 멈춤
	if _cfg.has("regen") and String(hit.get("element", "physical")) == String(_cfg["regen"].get("block_element", "fire")):
		_regen_block_until = clock + float(_cfg["regen"].get("block_time", 4.0))
	_reveal()
	var from_back: bool = signf(float(hit["from_x"]) - position.x) == -float(facing)
	# 방패병: 앞에서 온 가벼운 공격은 거의 막음. 등 뒤·강공격(다운·강한 경직)은 그대로
	if _cfg.has("front_guard") and not from_back and not heavy and state not in [State.HURT, State.DOWN, State.LOCKED]:
		dmg = maxi(1, roundi(dmg * float(_cfg["front_guard"])))
		stage.spawn_fx({"kind": "burst", "pos": position + Vector2(10 * facing, -20), "radius": 10.0, "color": Color(0.8, 0.85, 1), "life": 0.15})
		hp = maxi(0, hp - dmg)
		_update_hp_bar()
		_hp_back.visible = true
		hit["damage"] = dmg
		if hp <= 0:
			_die(hit)
		return
	# 기본 가드 (산적 견습생): 앞에서 온 가벼운 공격을 막음
	var from_front: bool = signf(float(hit["from_x"]) - position.x) == float(facing)
	if _cfg.has("guard_chance") and from_front and not hit.get("knockdown", false) and state in [State.APPROACH, State.RECOVER] \
			and randf() < float(_cfg["guard_chance"]):
		dmg = roundi(dmg * 0.2)
		stage.spawn_fx({"kind": "burst", "pos": position + Vector2(10 * facing, 0), "radius": 10.0, "color": Color(0.8, 0.85, 1), "life": 0.15})
		hp = maxi(1, hp - dmg)
		_update_hp_bar()
		hit["damage"] = dmg
		return
	hit["damage"] = dmg
	hp = maxi(0, hp - dmg)
	_update_hp_bar()
	_hp_back.visible = true
	_flash = 0.12
	_start_squash("monster_hit")
	# 독 슬라임: 맞으면 가까운 공격자 중독
	var attacker: Node2D = hit.get("attacker", null)
	if _cfg.has("poison_touch") and attacker is Player and attacker.position.distance_to(position) < 50.0 \
			and randf() < float(_cfg["poison_touch"]):
		(attacker as Player).try_apply_status("poison", 1)   # 드워프 독 저항도 적용
	if state in [State.GRABBED, State.THROWN]:
		if hp <= 0:
			_die(hit)
		return
	# 슈퍼아머: 이 값보다 약한 경직은 무시하고 하던 걸 계속함 (다운·강한 공격은 들어감)
	var armored: bool = _cfg.has("super_armor") and not hit.get("knockdown", false) \
			and float(hit.get("stagger", 0.0)) < float(_cfg["super_armor"])
	if armored and hp > 0:
		return
	_interrupt()
	if status.has("frozen"):
		if hp <= 0:
			_die(hit)
		return
	set_facing(signi(roundi(float(hit["from_x"]) - position.x)))
	var immune: bool = _cfg.get("knock_immune", false)
	_velocity = Vector2(0.0 if immune else float(hit.get("knockback", 0.0)), 0)
	if hp <= 0:
		_die(hit)
	elif hit.get("knockdown", false) and not immune:
		z_velocity = 220.0 if hit.get("launch", false) else 140.0
		_sprite.rotation = -PI / 2.0 * facing
		set_invulnerable(float(_cfg["knockdown_time"]))
		_set_state(State.DOWN)
	elif state != State.DOWN and not (immune and float(hit.get("stagger", 0.0)) < 40.0):
		_set_state(State.HURT)


func _die(hit: Dictionary) -> void:
	# 해골: 한 번 재조립 (신성으로 쓰러뜨리면 안 됨)
	if _cfg.has("revive") and not _revived and hit.get("element", "physical") != "holy":
		_revived = true
		_reviving = true
		_interrupt()
		_sprite.rotation = -PI / 2.0 * facing
		set_invulnerable(float(_cfg["revive"]))
		_set_state(State.DOWN)
		stage.schedule(float(_cfg["revive"]), func() -> void:
			_reviving = false
			if state == State.DOWN and not is_dead:
				hp = maxi(1, max_hp / 2)
				_update_hp_bar()
				_sprite.rotation = 0.0
				stage.spawn_fx({"kind": "burst", "pos": position, "radius": 16.0, "color": Color(0.9, 0.9, 0.8), "life": 0.3})
				_set_state(State.APPROACH))
		hp = 1
		return
	is_dead = true
	status.clear_all()
	z_velocity = 160.0
	_velocity.x = float(hit.get("knockback", 0.0)) * 1.2 + 60.0 * signf(float(hit.get("knockback", 1.0)))
	_sprite.rotation = -PI / 2.0 * facing
	_hp_back.visible = false
	hurtbox.set_deferred("monitorable", false)
	_release_token()
	_set_state(State.DEAD)
	# 좀비: 쓰러진 자리에 예고를 띄우고 잠시 뒤 자폭
	if _cfg.has("death_blast") and not is_training:
		_blast_armed = true
		stage.spawn_fx({"kind": "telegraph", "pos": position, "radius": float(_cfg["death_blast"]["radius"]), "color": Color(1, 0.4, 0.2), "life": 0.9})


func _wake() -> void:
	if _dormant:
		_dormant = false
		_cooldown = 0.2
		stage.spawn_fx({"kind": "burst", "pos": position + Vector2(0, -24), "radius": 18.0, "color": Color(0.8, 0.8, 0.75), "life": 0.25})


func _finish_death() -> void:
	if _blast_armed:
		_blast_armed = false
		var b: Dictionary = _cfg["death_blast"]
		stage.spawn_fx({"kind": "burst", "pos": position, "radius": float(b["radius"]), "color": Color.html(b.get("color", "ff8040")), "life": 0.3})
		stage.add_shake(2.5)
		AudioBus.sfx("explosion")
		for a: Player in stage.allies():
			if stage.in_ellipse(a.position, position, float(b["radius"])):
				stage.enemy_attack(self, a, float(b["coef"]), {"knockback": 90.0 * signf(a.position.x - position.x),
						"knockdown": true, "stagger": 40.0, "status": b.get("status", [])})
	# 슬라임: 죽으면 작은 슬라임으로 분열 (풀에 자리가 있을 때만)
	if _cfg.has("split") and not _split_done and not is_elite and _scale >= 1.0:
		_split_done = true
		stage.split_monster(self, int(_cfg["split"]))
	died.emit(self)    # 스테이지가 풀에 돌려놓음


func _on_dot(amount: int, _kind: String) -> void:
	if is_dead or state == State.INACTIVE:
		return
	hp = maxi(0, hp - amount)
	_update_hp_bar()
	_hp_back.visible = true
	stage.show_number(self, amount, "dot")
	if hp <= 0:
		_die({"knockback": 0.0})


func set_grabbed(on: bool) -> void:
	_interrupt()
	if on:
		_set_state(State.GRABBED)
	else:
		z = 0.0
		_set_state(State.HURT)


func can_be_grabbed() -> bool:
	return state == State.HURT and not is_boss and not _cfg.get("knock_immune", false) and float(_cfg.get("hover", 0.0)) <= 0.0


func throw(by: Node2D, vx: float, hit: Dictionary) -> void:
	_thrower = by
	_throw_hit = hit
	_throw_victims.clear()
	_velocity = Vector2(vx, 0)
	z_velocity = 150.0
	z = maxf(z, 8.0)
	_sprite.rotation = -PI / 2.0 * signf(vx)
	_set_state(State.THROWN)


func _fly_thrown(delta: float) -> void:
	z_velocity -= 900.0 * delta
	z = maxf(0.0, z + z_velocity * delta)
	for other: Node2D in stage.enemies():
		if other == self or _throw_victims.has(other):
			continue
		if absf(other.position.x - position.x) < 20.0 and absf(other.position.y - position.y) <= depth_tolerance:
			_throw_victims.append(other)
			stage.deal_hit(_thrower, other, _throw_hit)
	if z <= 0.0 and _state_timer > 0.1:
		var hit: Dictionary = _throw_hit.duplicate()
		hit["launch"] = false
		_set_state(State.DOWN)
		_velocity.x *= 0.3
		stage.deal_hit(_thrower, self, hit)


func _update_hp_bar() -> void:
	_hp_fill.size.x = roundf(20.0 * float(hp) / float(maxi(max_hp, 1)))


## 그림이 한 장이라 상태에 따라 살짝 움직여서 동작처럼 보이게 함
func _start_squash(kind: String) -> void:
	var v: Array = DataDB.get_tuning()["animation"]["squash"].get(kind, [])
	if v.size() >= 3:
		_squash = Vector3(float(v[0]), float(v[1]), float(v[2]))
		_squash_t = _squash.z


func _animate(delta: float) -> void:
	_sprite.flip_h = facing < 0
	var pos: Vector2 = Vector2.ZERO
	var shake: Vector2 = Vector2.ZERO   # 떨림은 따라가지 않고 바로 더함
	var tint: Color = status.tint()
	match state:
		State.APPROACH:
			if _velocity.length() > 1.0:
				_hop += delta * (9.0 if _cfg.get("hop", false) else 14.0)
				pos.y = -absf(sin(_hop)) * (6.0 if _cfg.get("hop", false) else 3.0)
			if float(_cfg.get("hover", 0.0)) > 0.0:
				pos.y += sin(clock * 6.0) * 2.0
		State.WINDUP:
			pos.x = -4.0 * facing
			shake.x = 1.0 if int(_state_timer * 30.0) % 2 == 0 else -1.0
			tint = Color(1.0, 0.75, 0.75)
		State.ATTACK:
			pos.x = 5.0 * facing
		State.HURT, State.GRABBED:
			shake.x = 2.0 if int(_state_timer * 40.0) % 2 == 0 else -2.0
		State.DEAD:
			visible = int(_state_timer * 16.0) % 2 == 0 if _state_timer > 0.45 else true
	if state in [State.APPROACH, State.WINDUP, State.ATTACK, State.RECOVER, State.HURT, State.LOCKED, State.GRABBED]:
		_sprite.rotation = 0.0
	if is_elite:
		tint = tint * Color(1.15, 0.95, 0.95)
	if is_golden:   # 황금빛으로 반짝임
		var g: float = 0.15 * sin(clock * 8.0)
		tint = tint * Color(1.55 + g, 1.3 + g, 0.45)
		if int(clock * 2.0) != int((clock - delta) * 2.0) and not is_dead:   # 0.5초마다 반짝이 고리
			stage.spawn_fx({"kind": "ring", "pos": position + Vector2(0, -18), "radius": 14.0, "color": Color(1.0, 0.9, 0.4), "life": 0.35})
	if _cfg.has("tint"):
		tint = tint * Color.html(_cfg["tint"])
	if _tempo() > 1.0:
		tint = tint * Color(1.3, 0.75, 0.7)
	if clock < _buff_until:
		tint = tint * Color(1.25, 0.85, 0.8)
	if _dormant:
		tint = Color(0.65, 0.65, 0.7)
		pos = Vector2.ZERO
	if is_stealthed():
		tint.a = float(_cfg["stealth"].get("alpha", 0.3))
	# 뒤로 빼기·내밀기가 한 프레임에 뚝 끊기지 않게 따라감 (튀는 높이는 바로)
	_anim_pos.x = lerpf(_anim_pos.x, pos.x, 1.0 - exp(-float(DataDB.get_tuning()["animation"]["monster_follow"]) * delta))
	_anim_pos.y = pos.y
	if _dormant:
		_anim_pos = Vector2.ZERO
	_sprite.position = (_anim_pos + shake).round()
	if _squash_t > 0.0:
		_squash_t = maxf(0.0, _squash_t - delta)
		var k: float = ease(_squash_t / _squash.z, 2.0)
		_sprite.scale = Vector2(_scale * lerpf(1.0, _squash.x, k), _scale * lerpf(1.0, _squash.y, k)) * _art_scale
	var fl: float = 1.4 if GameSettings.get_bool("reduce_flash") else 2.5   # 접근성: 번쩍임 줄이기
	_sprite.modulate = Color(fl, fl, fl) if _flash > 0.0 else tint
