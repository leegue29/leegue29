class_name Monster
extends BeltActor
## 일반 몬스터 (3단계: 고블린 정찰병 #1).
## 접근 → 공격 예고 → 찌르기 → 회복, 피격 경직, 넉다운, 사망.
## 몬스터 그림이 아직 한 장뿐이라 움직임은 코드로 연출함 (통통 튀기, 몸 젖히기, 깜빡임).
## 오브젝트 풀에서 쓰므로 만들 때 한 번 setup()하고, spawn()/deactivate()로 재사용한다.

enum State { INACTIVE, APPROACH, WINDUP, ATTACK, RECOVER, HURT, DOWN, DEAD }

static var attackers: int = 0     # 지금 공격 중(예고 포함)인 몬스터 수

var state: State = State.INACTIVE
var target: BeltActor
var monster_id: String = ""
var attack_power: float = 0.0

var _cfg: Dictionary = {}
var _sprite: Sprite2D
var _hp_back: ColorRect
var _hp_fill: ColorRect
var _state_timer: float = 0.0
var _cooldown: float = 0.0
var _velocity: Vector2 = Vector2.ZERO
var _side: int = 1                # 플레이어의 어느 쪽에 서려는지
var _holds_token: bool = false
var _hop: float = 0.0
var _flash: float = 0.0


func setup(id: String) -> void:
	monster_id = id
	_cfg = DataDB.get_tuning()["monsters"][id]
	var hurt: Array = _cfg["hurtbox"]
	setup_body(Vector2(float(hurt[0]), float(hurt[1])), LAYER_ENEMY_HURT, LAYER_PLAYER_HURT)
	_sprite = Sprite2D.new()
	_sprite.texture = load(_cfg["texture"])
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprite_meta.json"))
	var key: String = String(_cfg["texture"]).trim_prefix("res://assets/").trim_suffix(".png")
	var info: Dictionary = meta.get(key, {"cell": 96, "foot": [48, 90]})
	var cell: float = float(info["cell"])
	_sprite.offset = Vector2(cell / 2.0 - float(info["foot"][0]), cell / 2.0 - float(info["foot"][1]))
	body.add_child(_sprite)
	body.move_child(_sprite, 0)
	# 머리 위 HP바
	_hp_back = ColorRect.new()
	_hp_back.color = Color(0.1, 0.05, 0.05, 0.85)
	_hp_back.size = Vector2(22, 3)
	_hp_back.position = Vector2(-11, -float(hurt[1]) - 8)
	body.add_child(_hp_back)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.9, 0.2, 0.2)
	_hp_fill.size = Vector2(20, 1)
	_hp_fill.position = Vector2(1, 1)
	_hp_back.add_child(_hp_fill)


func spawn(pos: Vector2, floor_num: int, chase: BeltActor) -> void:
	position = pos
	target = chase
	max_hp = roundi(Combat.monster_hp(float(_cfg["base_hp"]), floor_num) * Combat.difficulty_mult("monster_hp"))
	hp = max_hp
	attack_power = Combat.monster_attack(float(_cfg["base_attack"]), floor_num) * Combat.difficulty_mult("monster_attack")
	defense = float(_cfg["defense"])
	is_dead = false
	z = 0.0
	invulnerable_until = 0.0
	clock = 0.0
	_velocity = Vector2.ZERO
	_side = 1 if pos.x > chase.position.x else -1
	_cooldown = randf_range(0.3, 1.0)
	_sprite.rotation = 0.0
	_sprite.modulate = Color.WHITE
	_hp_back.visible = false
	_update_hp_bar()
	_set_state(State.APPROACH)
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


func _physics_process(delta: float) -> void:
	if state == State.INACTIVE:
		return
	clock += delta
	_state_timer += delta
	_cooldown -= delta
	_flash = maxf(0.0, _flash - delta)
	var speed: Array = _cfg["move_speed"]

	match state:
		State.APPROACH:
			_approach(delta, Vector2(float(speed[0]), float(speed[1])))
		State.WINDUP:
			_velocity = Vector2.ZERO
			if _state_timer >= float(_cfg["windup"]):
				_set_state(State.ATTACK)
				_velocity = Vector2(float(_cfg["lunge"]) * 10.0 * facing, 0)
				open_hitbox(_cfg["hitbox"])
		State.ATTACK:
			_velocity = _velocity.move_toward(Vector2.ZERO, 900.0 * delta)
			for hit_target: BeltActor in collect_hits():
				var dmg: int = Combat.calc_damage(attack_power, 1.0, hit_target.defense)
				hit_target.receive_hit({"damage": dmg, "crit": false, "knockback": 70.0 * facing,
						"knockdown": false, "from_x": position.x})
				get_tree().call_group("stage", "on_player_hit", hit_target, dmg)
			if _state_timer >= float(_cfg["attack_time"]):
				close_hitbox()
				_set_state(State.RECOVER)
		State.RECOVER:
			_velocity = Vector2.ZERO
			if _state_timer >= float(_cfg["recover"]):
				_release_token()
				var cd: Array = _cfg["attack_cooldown"]
				_cooldown = randf_range(float(cd[0]), float(cd[1]))
				_set_state(State.APPROACH)
		State.HURT:
			_velocity = _velocity.move_toward(Vector2.ZERO, 400.0 * delta)
			if _state_timer >= float(_cfg["hitstun"]):
				_set_state(State.APPROACH)
		State.DOWN, State.DEAD:
			_velocity = _velocity.move_toward(Vector2.ZERO, 250.0 * delta)
			z_velocity -= 900.0 * delta
			z = maxf(0.0, z + z_velocity * delta)
			if state == State.DOWN and _state_timer >= float(_cfg["knockdown_time"]):
				_sprite.rotation = 0.0
				_set_state(State.APPROACH)
			elif state == State.DEAD and _state_timer >= 0.9:
				died.emit(self)    # 스테이지가 풀에 돌려놓음

	position += _velocity * delta
	update_body_height()
	_animate(delta)
	queue_redraw()


func _approach(delta: float, speed: Vector2) -> void:
	if target == null or target.is_dead:
		_velocity = Vector2.ZERO
		return
	var range_x: float = float(_cfg["attack_range"])
	# 플레이어 옆자리(앞뒤 어느 쪽이든)로 감. 너무 가까우면 물러남
	if absf(target.position.x - position.x) > range_x * 3.0:
		_side = 1 if position.x > target.position.x else -1
	var goal: Vector2 = Vector2(target.position.x + range_x * _side, target.position.y)
	var diff: Vector2 = goal - position
	var dir: Vector2 = Vector2(signf(diff.x) if absf(diff.x) > 3.0 else 0.0, signf(diff.y) if absf(diff.y) > 2.0 else 0.0)
	# 공격 차례가 아니면 한 발 떨어져서 기다림
	var can_attack: bool = _cooldown <= 0.0 and (_holds_token or attackers < int(_cfg["max_attackers"]))
	if not can_attack and absf(diff.x) < 24.0:
		dir.x = signf(position.x - target.position.x)
	_velocity = Vector2(dir.x * speed.x, dir.y * speed.y)
	set_facing(signi(roundi(target.position.x - position.x)))
	if can_attack and absf(diff.x) <= 6.0 and absf(target.position.y - position.y) <= depth_tolerance * 0.5:
		if not _holds_token:
			_holds_token = true
			attackers += 1
		_set_state(State.WINDUP)


func _release_token() -> void:
	if _holds_token:
		_holds_token = false
		attackers = maxi(0, attackers - 1)


func receive_hit(hit: Dictionary) -> void:
	if is_invulnerable() or state == State.INACTIVE:
		return
	hp = maxi(0, hp - int(hit["damage"]))
	_update_hp_bar()
	_hp_back.visible = true
	_flash = 0.12
	close_hitbox()
	_release_token()
	set_facing(signi(roundi(hit["from_x"] - position.x)))
	_velocity = Vector2(float(hit["knockback"]), 0)
	if hp <= 0:
		is_dead = true
		z_velocity = 160.0
		_velocity.x = float(hit["knockback"]) * 1.2 + 60.0 * signf(float(hit["knockback"]))
		_sprite.rotation = -PI / 2.0 * facing
		_hp_back.visible = false
		hurtbox.set_deferred("monitorable", false)
		_set_state(State.DEAD)
	elif hit.get("knockdown", false):
		z_velocity = 140.0
		_sprite.rotation = -PI / 2.0 * facing
		set_invulnerable(float(_cfg["knockdown_time"]))
		_set_state(State.DOWN)
	else:
		_set_state(State.HURT)


func _update_hp_bar() -> void:
	_hp_fill.size.x = roundf(20.0 * float(hp) / float(maxi(max_hp, 1)))


## 그림이 한 장이라 상태에 따라 살짝 움직여서 동작처럼 보이게 함
func _animate(delta: float) -> void:
	_sprite.flip_h = facing < 0
	var pos: Vector2 = Vector2.ZERO
	match state:
		State.APPROACH:
			if _velocity.length() > 1.0:
				_hop += delta * 14.0
				pos.y = -absf(sin(_hop)) * 3.0
		State.WINDUP:
			# 예고: 뒤로 젖히며 떨림
			pos.x = -4.0 * facing + (1.0 if int(_state_timer * 30.0) % 2 == 0 else -1.0)
			_sprite.modulate = Color(1.0, 0.75, 0.75)
		State.ATTACK:
			pos.x = 5.0 * facing
		State.HURT:
			pos.x = (2.0 if int(_state_timer * 40.0) % 2 == 0 else -2.0)
		State.DEAD:
			visible = int(_state_timer * 16.0) % 2 == 0 if _state_timer > 0.45 else true
	_sprite.position = pos.round()
	if state != State.WINDUP:
		_sprite.modulate = Color(2.5, 2.5, 2.5) if _flash > 0.0 else Color.WHITE
