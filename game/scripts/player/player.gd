class_name Player
extends BeltActor
## 조작 캐릭터 (3단계: 파이터 1명).
## 8방향 이동, 약공격 4타 콤보, 강공격(콤보 중 파생), 점프·점프 공격, 회피(무적).

signal hp_changed(hp: int, max_hp: int)

enum State { IDLE, MOVE, ATTACK, JUMP, DODGE, HURT, DEAD, VICTORY }

var state: State = State.IDLE
var stats: Dictionary = {}
var move_bounds: Rect2 = Rect2(0, 0, 640, 360)   # 스테이지가 정해 주는 이동 가능 범위
var controls_enabled: bool = true

var _cfg: Dictionary = {}
var _attacks: Dictionary = {}
var _combo_coefs: Array[float] = []
var _sprite: AnimatedSprite2D
var _attack_name: String = ""
var _attack_hit_done: bool = false
var _combo_index: int = 0
var _combo_queued: String = ""     # 버퍼에 들어간 다음 공격 이름
var _combo_reset_timer: float = 0.0
var _state_timer: float = 0.0
var _dodge_dir: Vector2 = Vector2.ZERO
var _dodge_ready_at: float = 0.0
var _dodge_invuln: float = 0.25
var _dodge_cooldown: float = 0.8
var _air_attacked: bool = false
var _velocity: Vector2 = Vector2.ZERO
var _speed: Vector2 = Vector2(110, 70)


func _ready() -> void:
	var tuning: Dictionary = DataDB.get_tuning()
	_cfg = tuning["player"]
	_attacks = tuning["attacks"]
	var class_id: String = _cfg["class"]
	var class_row: Dictionary = DataDB.get_row("class_base_stats", "class", class_id)
	var weapon: String = tuning["class_weapon"][class_id]
	stats = Combat.derive_stats(class_row, int(_cfg["level"]), float(tuning["weapons"][weapon]["attack"]))
	max_hp = stats["max_hp"]
	hp = max_hp
	defense = float(_cfg["defense"])

	# 갑옷 무게 → 이동 속도 배율 (data/armor_weights.csv)
	var armor_row: Dictionary = DataDB.get_row("armor_weights", "armor", class_row.get("armor", ""))
	var speed_mult: float = DataDB.parse_multiplier(armor_row.get("move_speed", "100%"), 1.0)
	_speed = Vector2(float(_cfg["walk_speed"][0]), float(_cfg["walk_speed"][1])) * speed_mult

	# 계수·회피 수치 (data/common_actions.csv, 기획서 1-5)
	_combo_coefs = DataDB.parse_percent_list(DataDB.get_row("common_actions", "action", "light_combo").get("coef", ""))
	var dodge_note: String = DataDB.get_row("common_actions", "action", "dodge").get("note", "")
	_dodge_invuln = DataDB.parse_number_at(dodge_note, 0, float(_cfg["dodge_invuln_fallback"]))
	_dodge_cooldown = DataDB.parse_number_at(dodge_note, 1, float(_cfg["dodge_cooldown_fallback"]))

	var hurt: Array = _cfg["hurtbox"]
	setup_body(Vector2(float(hurt[0]), float(hurt[1])), LAYER_PLAYER_HURT, LAYER_ENEMY_HURT)
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = load("res://assets/characters/%s/%s_frames.tres" % [class_id, class_id])
	_sprite.offset = _foot_offset("characters/%s/base" % class_id)
	_sprite.animation_finished.connect(_on_animation_finished)
	_sprite.frame_changed.connect(_on_frame_changed)
	body.add_child(_sprite)
	body.move_child(_sprite, 0)
	_play("idle")
	hp_changed.emit(hp, max_hp)
	print("[Player] %s Lv%d HP %d 물리공격 %.0f 치명 %.1f%% 회피 무적 %.2f초/쿨 %.1f초" % [
		class_id, _cfg["level"], max_hp, stats["phys_attack"], stats["crit_rate"] * 100.0, _dodge_invuln, _dodge_cooldown])


func _foot_offset(key: String) -> Vector2:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprite_meta.json"))
	var info: Dictionary = meta.get(key, {})
	var cell: float = info.get("cell", 96)
	var foot: Array = info.get("foot", [cell / 2.0, cell])
	return Vector2(cell / 2.0 - float(foot[0]), cell / 2.0 - float(foot[1]))


func _physics_process(delta: float) -> void:
	clock += delta
	_state_timer += delta
	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_index = 0
	var input: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down") if controls_enabled else Vector2.ZERO

	match state:
		State.IDLE, State.MOVE:
			_velocity = Vector2(input.x * _speed.x, input.y * _speed.y)
			set_facing(signi(roundi(input.x * 10.0)))
			var want: State = State.MOVE if input != Vector2.ZERO else State.IDLE
			if want != state:
				state = want
				_play("walk" if want == State.MOVE else "idle")
			_read_action_input(input)
		State.ATTACK:
			_velocity = _velocity.move_toward(Vector2.ZERO, 600.0 * delta)
			_read_combo_input()
			_check_attack_hits()
		State.JUMP:
			_velocity = Vector2(input.x * _speed.x, input.y * _speed.y * 0.6)
			if not _air_attacked:
				set_facing(signi(roundi(input.x * 10.0)))
			z_velocity -= float(_cfg["gravity"]) * delta
			z += z_velocity * delta
			if controls_enabled and not _air_attacked and Input.is_action_just_pressed("attack_light"):
				_air_attacked = true
				_start_attack("jump_attack")
				state = State.JUMP   # 공중 상태 유지, 판정만 켬
			if _attack_name == "jump_attack":
				_check_attack_hits()
			if z <= 0.0:
				_land()
		State.DODGE:
			_velocity = _dodge_dir * float(_cfg["dodge_speed"])
			if _state_timer >= float(_cfg["dodge_time"]):
				_to_idle()
		State.HURT:
			_velocity = _velocity.move_toward(Vector2.ZERO, 500.0 * delta)
			if _state_timer >= float(_cfg["hurt_stun"]):
				_to_idle()
		State.DEAD, State.VICTORY:
			_velocity = Vector2.ZERO

	position += _velocity * delta
	position.x = clampf(position.x, move_bounds.position.x, move_bounds.end.x)
	position.y = clampf(position.y, move_bounds.position.y, move_bounds.end.y)
	update_body_height()
	_sprite.flip_h = facing < 0
	queue_redraw()


func _read_action_input(input: Vector2) -> void:
	if not controls_enabled:
		return
	if Input.is_action_just_pressed("dodge") and clock >= _dodge_ready_at:
		_start_dodge(input)
	elif Input.is_action_just_pressed("jump"):
		_start_jump()
	elif Input.is_action_just_pressed("attack_heavy"):
		_start_attack("heavy")
	elif Input.is_action_just_pressed("attack_light"):
		_start_attack("attack_%d" % (_combo_index + 1))


## 공격 중 다음 입력을 버퍼에 담음 (약공격 → 다음 타, 강공격 → 파생기)
func _read_combo_input() -> void:
	if not controls_enabled:
		return
	if _attack_name.begins_with("attack_") and _combo_index < _combo_coefs.size():
		if Input.is_action_just_pressed("attack_light"):
			_combo_queued = "attack_%d" % (_combo_index + 1)
		elif Input.is_action_just_pressed("attack_heavy"):
			_combo_queued = "heavy"
	if Input.is_action_just_pressed("dodge") and _attack_hit_done and clock >= _dodge_ready_at:
		_start_dodge(Input.get_vector("move_left", "move_right", "move_up", "move_down"))


func _start_attack(attack_name: String) -> void:
	_attack_name = attack_name
	_attack_hit_done = false
	_combo_queued = ""
	if attack_name.begins_with("attack_"):
		_combo_index = int(attack_name.substr(7))
		_combo_reset_timer = 0.0
	else:
		_combo_index = 0
	if attack_name != "jump_attack":
		state = State.ATTACK
		var input_x: float = Input.get_axis("move_left", "move_right") if controls_enabled else 0.0
		set_facing(signi(roundi(input_x * 10.0)))
		_velocity = Vector2(float(_attacks[attack_name]["lunge"]) * 8.0 * facing, 0)
	_state_timer = 0.0
	_play(attack_name)


func _check_attack_hits() -> void:
	if _attack_name == "":
		return
	for target: BeltActor in collect_hits():
		var atk: Dictionary = _attacks[_attack_name]
		var crit: bool = Combat.roll_crit(stats["crit_rate"])
		var dmg: int = Combat.calc_damage(stats["phys_attack"], _attack_coef(atk), target.defense,
				1.0, Combat.CRIT_MULT if crit else 1.0)
		target.receive_hit({
			"damage": dmg, "crit": crit,
			"knockback": float(atk["knockback"]) * facing,
			"knockdown": atk.get("knockdown", false),
			"from_x": position.x,
		})
		get_tree().call_group("stage", "on_hit_landed", target, dmg, crit,
				float(atk["hitstop"]), float(atk["shake"]))


func _attack_coef(atk: Dictionary) -> float:
	var parts: PackedStringArray = String(atk["coef"]).split(":")
	var row: Dictionary = DataDB.get_row("common_actions", "action", parts[0])
	var coefs: Array[float] = DataDB.parse_percent_list(row.get("coef", ""))
	var index: int = int(parts[1]) if parts.size() > 1 else 0
	return coefs[index] if index < coefs.size() else 1.0


func _on_frame_changed() -> void:
	if _attack_name == "" or not _attacks.has(_attack_name):
		return
	var atk: Dictionary = _attacks[_attack_name]
	var hit_frame: int = int(atk["hit_frame"])
	if _sprite.frame == hit_frame:
		open_hitbox(atk["hitbox"])
	elif _sprite.frame == hit_frame + 1:
		close_hitbox()
		_attack_hit_done = true
		# 버퍼에 다음 공격이 있으면 판정 직후 바로 이어감 (손맛을 위해 끝까지 기다리지 않음)
		if _combo_queued != "" and state == State.ATTACK:
			_start_attack(_combo_queued)


func _on_animation_finished() -> void:
	match state:
		State.IDLE:
			if _sprite.animation == "jump_land":
				_play("idle")
		State.ATTACK:
			close_hitbox()
			if _combo_queued != "":
				_start_attack(_combo_queued)
				return
			_combo_reset_timer = float(_cfg["combo_reset"])
			if _combo_index >= _combo_coefs.size() or _attack_name == "heavy":
				_combo_index = 0
			_attack_name = ""
			_to_idle()
		State.JUMP:
			if _attack_name == "jump_attack":
				close_hitbox()
				_attack_name = ""
				_play("jump_air")
			elif _sprite.animation == "jump_up":
				_play("jump_air")


func _start_jump() -> void:
	state = State.JUMP
	z_velocity = float(_cfg["jump_velocity"])
	_air_attacked = false
	_play("jump_up")


func _land() -> void:
	z = 0.0
	z_velocity = 0.0
	close_hitbox()
	_attack_name = ""
	_to_idle()
	_play("jump_land")
	_state_timer = 0.0


func _start_dodge(input: Vector2) -> void:
	_dodge_dir = input.normalized() if input != Vector2.ZERO else Vector2(facing, 0)
	set_facing(signi(roundi(_dodge_dir.x * 10.0)))
	_dodge_ready_at = clock + _dodge_cooldown
	set_invulnerable(_dodge_invuln)
	close_hitbox()
	_attack_name = ""
	_combo_queued = ""
	state = State.DODGE
	_state_timer = 0.0
	_play("dodge")


func _to_idle() -> void:
	state = State.IDLE
	_state_timer = 0.0
	if _sprite.animation != "jump_land" or not _sprite.is_playing():
		_play("idle")


func receive_hit(hit: Dictionary) -> void:
	if is_invulnerable() or state == State.VICTORY:
		return
	hp = maxi(0, hp - int(hit["damage"]))
	hp_changed.emit(hp, max_hp)
	close_hitbox()
	_attack_name = ""
	_combo_queued = ""
	_combo_index = 0
	z = 0.0
	z_velocity = 0.0
	if hp <= 0:
		is_dead = true
		state = State.DEAD
		_play("death")
		died.emit(self)
		return
	state = State.HURT
	_state_timer = 0.0
	set_invulnerable(float(_cfg["invuln_after_hurt"]))
	set_facing(signi(roundi(hit["from_x"] - position.x)))
	_velocity = Vector2(float(hit["knockback"]), 0)
	_play("hurt")


func celebrate() -> void:
	state = State.VICTORY
	controls_enabled = false
	_play("victory")


func _play(anim: String) -> void:
	if _sprite.sprite_frames.has_animation(anim):
		_sprite.play(anim)
	else:
		push_warning("[Player] 없는 동작: %s" % anim)


## 공중에서 깜빡임 등 상태 표시용
func _process(_delta: float) -> void:
	if state == State.DODGE or (is_invulnerable() and state != State.DEAD):
		_sprite.modulate.a = 0.55 if (Time.get_ticks_msec() / 60) % 2 == 0 else 1.0
	else:
		_sprite.modulate.a = 1.0
