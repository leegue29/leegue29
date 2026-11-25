class_name FloorStage
extends Node2D
## 층 하나. 구역마다 화면을 고정하고 웨이브를 차례로 내보냄 → 다 잡으면 "GO →" → 다음 구역.
## 파티(최대 5명): 리더 1명은 사람이 조작, 나머지는 AI. Tab/E로 리더 교체(쿨타임), 리더가 쓰러지면 자동 교체.
## 피해 계산(deal_hit), 타격 멈춤·화면 흔들림·피해 숫자, 투사체·이펙트 풀, 시간 예약(schedule)도 여기서 처리.

enum Phase { FIGHT, WAVE_BREAK, GO, CLEAR, OVER }

const VIEW_W: float = 640.0
const EDGE: float = 12.0
const MAX_DAMAGE_NUMBERS: int = 30   # 기획서 9-4
const MAX_PROJECTILES: int = 60      # 기획서 9-4
const MAX_FX: int = 80

@export var stage_id: String = "floor_01"
@export var auto_waves: bool = true            # 테스트에서는 끄고 직접 몬스터를 놓음
@export var roster_override: Array = []        # 테스트용 출진 명단 (비어 있으면 tuning의 party.roster)

var party: Array[Player] = []
var leader: Player
var phase: Phase = Phase.FIGHT
var band: Vector2 = Vector2(258, 344)
var depth_tolerance: float = 12.0

var _cfg: Dictionary = {}
var _feel: Dictionary = {}
var _tuning: Dictionary = {}
var _floor_num: int = 1
var _zones: Array = []
var _zone: int = 0
var _wave: int = 0
var _pending: int = 0
var _spawn_side: int = 1
var _phase_timer: float = 0.0
var _camera: Camera2D
var _actors: Node2D
var _effects: Node2D
var _hud: Hud
var _monster_pool: ObjectPool
var _number_pool: ObjectPool
var _projectile_pool: ObjectPool
var _fx_pool: ObjectPool
var _shake: float = 0.0
var _hitstop_left: float = 0.0
var _scheduled: Array = []          # [남은 시간, Callable]
var _swap_ready_at: float = 0.0
var _game_time: float = 0.0


func _ready() -> void:
	add_to_group("stage")
	randomize()
	_tuning = DataDB.get_tuning()
	_cfg = _tuning["stages"][stage_id]
	_feel = _tuning["feel"]
	_floor_num = int(_cfg["floor"])
	band = Vector2(float(_tuning["floor_band"][0]), float(_tuning["floor_band"][1]))
	depth_tolerance = float(_tuning.get("depth_tolerance", 12))
	_zones = _cfg["zones"]
	GameState.current_floor = _floor_num
	GameState.in_battle = true

	var bg: StageBackground = StageBackground.new()
	add_child(bg)
	bg.build(_cfg["background"])
	_actors = Node2D.new()
	_actors.name = "Actors"
	_actors.y_sort_enabled = true
	add_child(_actors)
	_effects = Node2D.new()
	_effects.name = "Effects"
	_effects.z_index = 50
	add_child(_effects)

	# 파티 (기획서 2-7: 최대 5명)
	var party_cfg: Dictionary = _tuning["party"]
	var roster: Array = roster_override if not roster_override.is_empty() else party_cfg["roster"]
	for i: int in (roster.size() if not roster_override.is_empty() else mini(roster.size(), 5)):
		var p: Player = Player.new()
		p.setup(roster[i], int(party_cfg["level"]), i, self)
		p.position = Vector2(float(_zones[0]["left"]) + 140.0 - 30.0 * i, (band.x + band.y) / 2.0 + [0, -20, 20, -34, 34, 0][i % 6])
		_actors.add_child(p)
		p.died.connect(_on_member_died)
		party.append(p)
	_set_leader(party[0])

	# 오브젝트 풀: 층에 들어갈 때 미리 만들어 둠 (기획서 9-4)
	var monster_id: String = _cfg["monster"]
	var make_monster: Callable = func() -> Node:
		var m: Monster = Monster.new()
		m.setup(monster_id, self)
		m.died.connect(_on_monster_died)
		return m
	_monster_pool = ObjectPool.new(_actors, make_monster, int(_cfg["pool_size"]))
	_number_pool = ObjectPool.new(_effects, func() -> Node: return DamageNumber.new(), MAX_DAMAGE_NUMBERS)
	_projectile_pool = ObjectPool.new(_actors, func() -> Node: return Projectile.new(), MAX_PROJECTILES)
	_fx_pool = ObjectPool.new(_effects, func() -> Node: return SkillFx.new(), MAX_FX)

	_camera = Camera2D.new()
	add_child(_camera)
	_hud = Hud.new()
	add_child(_hud)
	_hud.set_go_blink(float(_feel["go_blink"]))
	_hud.bind_party(party)
	_hud.set_leader(leader)

	var mrow: Dictionary = DataDB.get_monster(monster_id)
	print("[FloorStage] %s: %d층, 몬스터 #%s(%s, 약점 %s), 구역 %d개, 파티 %d명" % [
		stage_id, _floor_num, monster_id, mrow.get("name", "?"), mrow.get("weakness", "?"), _zones.size(), party.size()])
	if auto_waves:
		_start_zone(0)
	else:
		phase = Phase.WAVE_BREAK
		_phase_timer = -INF


## 테스트용: 몬스터 하나를 바로 꺼내 놓음
func spawn_monster_at(pos: Vector2, hp_override: int = 0) -> Monster:
	var m: Monster = _monster_pool.acquire() as Monster
	if m == null:
		return null
	m.spawn(pos, _floor_num)
	if hp_override > 0:
		m.max_hp = hp_override
		m.hp = hp_override
	return m


# ---------------------------------------------------------------- 파티·리더

func _set_leader(p: Player) -> void:
	if leader != null:
		leader.controlled = false
		leader.queue_redraw()
	leader = p
	if p != null:
		p.controlled = true
		p.queue_redraw()
	if _hud != null:
		_hud.set_leader(p)


func allies() -> Array[Player]:
	var out: Array[Player] = []
	for p: Player in party:
		if not p.is_dead:
			out.append(p)
	return out


func nearest_ally(pos: Vector2) -> Player:
	var best: Player = null
	var best_d: float = INF
	for p: Player in allies():
		var d: float = p.position.distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = p
	return best


func follower_slot(p: Player) -> int:
	var i: int = 0
	for q: Player in allies():
		if q == leader:
			continue
		if q == p:
			return i
		i += 1
	return i


func party_needs_heal() -> bool:
	for p: Player in allies():
		if float(p.hp) / float(p.max_hp) < 0.5:
			return true
	return false


func _swap_leader(step: int) -> void:
	var alive: Array[Player] = allies()
	if alive.size() <= 1 or _game_time < _swap_ready_at:
		return
	var i: int = alive.find(leader)
	_set_leader(alive[(i + step + alive.size()) % alive.size()])
	_swap_ready_at = _game_time + float(_tuning["party"]["swap_cooldown"])
	print("[FloorStage] 리더 교체 → %s" % leader.class_id)


func _on_member_died(actor: BeltActor) -> void:
	print("[FloorStage] %s 쓰러짐" % (actor as Player).class_id)
	var alive: Array[Player] = allies()
	if alive.is_empty():
		phase = Phase.OVER
		_phase_timer = 0.0
		_hud.show_center("UI_GAME_OVER", "UI_RETRY_HINT")
		print("[FloorStage] 파티 전멸")
	elif actor == leader:
		_set_leader(alive[0])   # 리더가 쓰러지면 다음 사람이 바로 이어받음 (쿨타임 없음)


# ---------------------------------------------------------------- 구역·웨이브

func _zone_left(i: int) -> float:
	return float(_zones[i]["left"])


func _start_zone(i: int) -> void:
	_zone = i
	_wave = 0
	_start_wave()


func _start_wave() -> void:
	var waves: Array = _zones[_zone]["waves"]
	_pending = int(waves[_wave])
	phase = Phase.FIGHT
	_hud.set_wave(_zone + 1, _zones.size(), _wave + 1, waves.size())
	print("[FloorStage] 구역 %d 웨이브 %d: %d마리" % [_zone + 1, _wave + 1, _pending])


func _process(delta: float) -> void:
	_phase_timer += delta
	if _hitstop_left > 0.0:
		_hitstop_left -= delta / maxf(Engine.time_scale, 0.001)
		if _hitstop_left <= 0.0:
			_hitstop_left = 0.0
			Engine.time_scale = 1.0
	if phase in [Phase.FIGHT, Phase.WAVE_BREAK, Phase.GO]:
		if Input.is_action_just_pressed("swap_next"):
			_swap_leader(1)
		elif Input.is_action_just_pressed("swap_prev"):
			_swap_leader(-1)

	match phase:
		Phase.FIGHT:
			_spawn_pending()
			if _pending == 0 and enemies().is_empty() and _monster_pool.active_count() == 0:
				_on_wave_cleared()
		Phase.WAVE_BREAK:
			if _phase_timer >= float(_cfg["wave_delay"]):
				_wave += 1
				_start_wave()
		Phase.GO:
			if _zone + 1 < _zones.size() and _camera.position.x >= _zone_left(_zone + 1) + VIEW_W / 2.0 - 1.0:
				_hud.show_go(false)
				_start_zone(_zone + 1)
		Phase.OVER:
			if _phase_timer > 1.0 and Input.is_action_just_pressed("attack_light"):
				Engine.time_scale = 1.0
				get_tree().reload_current_scene()

	_recycle()
	_update_camera(delta)
	_hud.set_swap_ready(maxf(0.0, _swap_ready_at - _game_time))


func _physics_process(delta: float) -> void:
	_game_time += delta
	# 예약된 일 처리 (게임 시간 기준이라 히트스톱·배속에 맞춰 늦춰짐)
	if not _scheduled.is_empty():
		var due: Array = []
		for item: Array in _scheduled:
			item[0] = float(item[0]) - delta
			if float(item[0]) <= 0.0:
				due.append(item)
		for item: Array in due:
			_scheduled.erase(item)
			(item[1] as Callable).call()


func schedule(delay: float, fn: Callable) -> void:
	if delay <= 0.0:
		fn.call()
	else:
		_scheduled.append([delay, fn])


func _spawn_pending() -> void:
	while _pending > 0:
		var m: Monster = _monster_pool.acquire() as Monster
		if m == null:
			return   # 동시 상한(풀 크기 7)에 걸리면 앞 몬스터가 줄 때까지 기다림
		var left: float = _zone_left(_zone)
		var x: float = left - 14.0 if _spawn_side < 0 else left + VIEW_W + 14.0
		_spawn_side = -_spawn_side
		m.spawn(Vector2(x, randf_range(band.x, band.y)), _floor_num, float(_cfg.get("monster_hp_mult", 1.0)))
		_pending -= 1


func _on_wave_cleared() -> void:
	var waves: Array = _zones[_zone]["waves"]
	_phase_timer = 0.0
	if _wave + 1 < waves.size():
		phase = Phase.WAVE_BREAK
	elif _zone + 1 < _zones.size():
		phase = Phase.GO
		_hud.show_go(true)
		print("[FloorStage] 구역 %d 클리어 → GO" % (_zone + 1))
	else:
		phase = Phase.CLEAR
		GameState.in_battle = false
		for p: Player in allies():
			p.celebrate()
		_hud.show_center("UI_STAGE_CLEAR", "", [_floor_num])
		print("[FloorStage] 층 클리어")


func _on_monster_died(actor: BeltActor) -> void:
	_monster_pool.release(actor)


# ---------------------------------------------------------------- 적 찾기

func enemies() -> Array[Node2D]:
	var out: Array[Node2D] = []
	for n: Node in _monster_pool.active_nodes():
		var m: Monster = n as Monster
		if not m.is_dead and m.state != Monster.State.INACTIVE:
			out.append(m)
	return out


func nearest_enemy(pos: Vector2, max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d: float = max_dist * max_dist
	for m: Node2D in enemies():
		var d: float = m.position.distance_squared_to(pos)
		if d <= best_d:
			best_d = d
			best = m
	return best


## 앞쪽 range 안 + 깊이 허용 범위 안
func enemies_in_front(p: BeltActor, reach: float, include_close: bool = false) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for m: Node2D in enemies():
		var dx: float = (m.position.x - p.position.x) * p.facing
		if dx >= (-20.0 if include_close else -8.0) and dx <= reach and absf(m.position.y - p.position.y) <= depth_tolerance * 1.5:
			out.append(m)
	return out


## 바닥 위 타원 범위 (깊이 방향은 납작하게)
func enemies_in_circle(center: Vector2, radius: float) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for m: Node2D in enemies():
		var dx: float = (m.position.x - center.x) / radius
		var dy: float = (m.position.y - center.y) / maxf(radius * 0.45, depth_tolerance)
		if dx * dx + dy * dy <= 1.0:
			out.append(m)
	return out


func enemies_on_screen() -> Array[Node2D]:
	var out: Array[Node2D] = []
	var left: float = _camera.position.x - VIEW_W / 2.0
	for m: Node2D in enemies():
		if m.position.x >= left - 8.0 and m.position.x <= left + VIEW_W + 8.0:
			out.append(m)
	return out


func screen_center() -> Vector2:
	return Vector2(_camera.position.x, (band.x + band.y) / 2.0)


# ---------------------------------------------------------------- 피해 (아군 → 적)

## 공격 한 번을 계산하고 적용. p = {coef, element, status[id,n], knockback, knockdown, launch, stagger, crit, bonus_vs, bonus, hitstop, shake, skill}
func deal_hit(attacker: Node2D, target: Node2D, p: Dictionary) -> int:
	var m: Monster = target as Monster
	if m == null or m.is_dead or m.state == Monster.State.INACTIVE or attacker == null:
		return 0
	var atk_member: Player = attacker as Player
	var element: String = p.get("element", "physical")
	var emult: float = Combat.element_mult(element, m.weakness)
	if p.has("bonus_vs") and String(p["bonus_vs"]) in m.element.split("|"):
		emult *= float(p.get("bonus", 1.5))
	emult *= m.status.consume_freeze_bonus()
	var crit: bool = bool(p.get("crit", false)) or Combat.roll_crit(atk_member.stats["crit_rate"])
	var attack: float = Combat.attack_for_element(atk_member.stats, element)
	var dmg: int = Combat.calc_damage(attack, float(p.get("coef", 1.0)), m.defense, emult, Combat.CRIT_MULT if crit else 1.0)
	m.receive_hit({
		"damage": dmg, "crit": crit, "from_x": attacker.position.x,
		"knockback": float(p.get("knockback", 0.0)), "knockdown": p.get("knockdown", false),
		"launch": p.get("launch", false), "stagger": float(p.get("stagger", 20)),
	})
	var st: Array = p.get("status", [])
	if st.size() >= 2 and not m.is_dead:
		m.status.apply(st[0], int(st[1]))
	if p.get("skill", "") == "" or atk_member.skills.get("ultimate", {}).get("id", "") != p.get("skill", ""):
		atk_member.gain_ult(float(_tuning["player"]["ult_gain_hit"]))
	atk_member.damage_dealt += dmg
	show_number(m, dmg, "crit" if crit else ("weak" if emult > 1.01 else "normal"))
	# 손맛: 리더의 타격만 멈춤을 크게, 동료 타격은 살짝 흔들기만
	if atk_member.controlled:
		_hitstop(float(p.get("hitstop", 0.05)) * (1.4 if crit else 1.0))
		_shake = maxf(_shake, float(p.get("shake", 1.0)) * (1.5 if crit else 1.0))
	else:
		_shake = maxf(_shake, float(p.get("shake", 1.0)) * 0.3)
	return dmg


func on_player_hit(target: BeltActor) -> void:
	if target == leader:
		_hitstop(0.04)
		_shake = maxf(_shake, 2.0)


func on_skill_cast(member: Player, row: Dictionary) -> void:
	if member == leader:
		_hud.popup_skill(tr("SKILL_" + String(row["id"]).to_upper()))


func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _hitstop(seconds: float) -> void:
	if seconds <= 0.0:
		return
	Engine.time_scale = 0.05
	_hitstop_left = maxf(_hitstop_left, seconds)


# ---------------------------------------------------------------- 풀에서 꺼내 쓰는 것들

## kind: normal, crit, weak, player, heal, dot, miss
func show_number(target: Node2D, amount: int, kind: String) -> void:
	var n: DamageNumber = _number_pool.acquire(true) as DamageNumber
	var z_off: float = (target as BeltActor).z if target is BeltActor else 0.0
	var pos: Vector2 = target.position + Vector2(randf_range(-6, 6), -62.0 - z_off)
	n.show_number(pos, amount, kind, float(_feel["damage_number_time"]), float(_feel["damage_number_rise"]))


func spawn_projectile(params: Dictionary) -> void:
	var p: Projectile = _projectile_pool.acquire(true) as Projectile
	p.setup(params)


func spawn_fx(params: Dictionary) -> void:
	var fx: SkillFx = _fx_pool.acquire(true) as SkillFx
	fx.setup(params)


func _recycle() -> void:
	for n: Node in _number_pool.active_nodes():
		if (n as DamageNumber).is_finished():
			_number_pool.release(n)
	for n: Node in _projectile_pool.active_nodes():
		if (n as Projectile).is_finished():
			_projectile_pool.release(n)
	for n: Node in _fx_pool.active_nodes():
		if (n as SkillFx).is_finished():
			_fx_pool.release(n)


# ---------------------------------------------------------------- 카메라

func _update_camera(delta: float) -> void:
	if leader == null:
		return
	var left: float = _zone_left(_zone)
	var min_c: float = left + VIEW_W / 2.0
	var max_c: float = min_c
	if phase == Phase.GO and _zone + 1 < _zones.size():
		max_c = _zone_left(_zone + 1) + VIEW_W / 2.0
	var want: float = clampf(leader.position.x, min_c, max_c)
	var cam_x: float = maxf(_camera.position.x, want) if phase == Phase.GO else want
	_camera.position = Vector2(roundf(cam_x), 180.0)
	var bounds: Rect2 = Rect2(cam_x - VIEW_W / 2.0 + EDGE, band.x,
			VIEW_W - EDGE * 2.0 + (VIEW_W if phase == Phase.GO else 0.0), band.y - band.x)
	for p: Player in party:
		p.move_bounds = bounds
	if _shake > 0.0:
		_camera.offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake)).round()
		_shake = maxf(0.0, _shake - float(_feel["shake_decay"]) * delta)
	else:
		_camera.offset = Vector2.ZERO


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	GameState.in_battle = false
