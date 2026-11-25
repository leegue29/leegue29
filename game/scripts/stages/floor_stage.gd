class_name FloorStage
extends Node2D
## 층 하나 (3단계: 1층 프로토타입).
## 구역마다 화면을 고정하고 웨이브를 차례로 내보냄 → 다 잡으면 "GO →" → 다음 구역으로 걸어가면 다시 고정.
## 타격 멈춤(히트스톱)·화면 흔들림·피해 숫자도 여기서 처리 (group "stage"로 호출됨).

enum Phase { FIGHT, WAVE_BREAK, GO, CLEAR, OVER }

const VIEW_W: float = 640.0
const EDGE: float = 12.0
const MAX_DAMAGE_NUMBERS: int = 30   # 기획서 9-4

@export var stage_id: String = "floor_01"

var player: Player
var phase: Phase = Phase.FIGHT

var _cfg: Dictionary = {}
var _feel: Dictionary = {}
var _floor_num: int = 1
var _band: Vector2 = Vector2(258, 344)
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
var _shake: float = 0.0
var _hitstop_left: float = 0.0


func _ready() -> void:
	add_to_group("stage")
	randomize()
	var tuning: Dictionary = DataDB.get_tuning()
	_cfg = tuning["stages"][stage_id]
	_feel = tuning["feel"]
	_floor_num = int(_cfg["floor"])
	_band = Vector2(float(tuning["floor_band"][0]), float(tuning["floor_band"][1]))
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

	player = Player.new()
	player.position = Vector2(float(_zones[0]["left"]) + 120.0, (_band.x + _band.y) / 2.0)
	_actors.add_child(player)
	player.died.connect(_on_player_died)

	# 오브젝트 풀: 층에 들어갈 때 미리 만들어 둠 (기획서 9-4)
	var monster_id: String = _cfg["monster"]
	var make_monster: Callable = func() -> Node:
		var m: Monster = Monster.new()
		m.setup(monster_id)
		m.died.connect(_on_monster_died)
		return m
	_monster_pool = ObjectPool.new(_actors, make_monster, int(_cfg["pool_size"]))
	_number_pool = ObjectPool.new(_effects, func() -> Node: return DamageNumber.new(), MAX_DAMAGE_NUMBERS)

	_camera = Camera2D.new()
	add_child(_camera)
	_hud = Hud.new()
	add_child(_hud)
	_hud.set_go_blink(float(_feel["go_blink"]))
	player.hp_changed.connect(_hud.set_hp)
	_hud.set_hp(player.hp, player.max_hp)

	var mrow: Dictionary = DataDB.get_monster(monster_id)
	print("[FloorStage] %s: %d층, 몬스터 #%s(%s, 약점 %s), 구역 %d개" % [
		stage_id, _floor_num, monster_id, mrow.get("name", "?"), mrow.get("weakness", "?"), _zones.size()])
	_start_zone(0)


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
	# 히트스톱은 '느려지지 않은 시간'으로 셈 (벽시계가 아니라 프레임 기준이라 빨리 감기 테스트에서도 같음)
	if _hitstop_left > 0.0:
		_hitstop_left -= delta / maxf(Engine.time_scale, 0.001)
		if _hitstop_left <= 0.0:
			_hitstop_left = 0.0
			Engine.time_scale = 1.0

	match phase:
		Phase.FIGHT:
			_spawn_pending()
			if _pending == 0 and _monster_pool.active_count() == 0:
				_on_wave_cleared()
		Phase.WAVE_BREAK:
			if _phase_timer >= float(_cfg["wave_delay"]):
				_wave += 1
				_start_wave()
		Phase.GO:
			if _zone + 1 < _zones.size() and _camera_center_x() >= _zone_left(_zone + 1) + VIEW_W / 2.0 - 1.0:
				_hud.show_go(false)
				_start_zone(_zone + 1)
		Phase.OVER:
			if _phase_timer > 1.0 and Input.is_action_just_pressed("attack_light"):
				Engine.time_scale = 1.0
				get_tree().reload_current_scene()

	_recycle_numbers()
	_update_camera(delta)


func _spawn_pending() -> void:
	while _pending > 0:
		var m: Monster = _monster_pool.acquire() as Monster
		if m == null:
			return   # 동시 상한(풀 크기)에 걸리면 앞 몬스터가 줄 때까지 기다림
		var left: float = _zone_left(_zone)
		var x: float = left - 14.0 if _spawn_side < 0 else left + VIEW_W + 14.0
		_spawn_side = -_spawn_side
		m.spawn(Vector2(x, randf_range(_band.x, _band.y)), _floor_num, player)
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
		player.celebrate()
		_hud.show_center("UI_STAGE_CLEAR", "", [_floor_num])
		print("[FloorStage] 층 클리어")


func _on_monster_died(actor: BeltActor) -> void:
	_monster_pool.release(actor)


func _on_player_died(_actor: BeltActor) -> void:
	phase = Phase.OVER
	_phase_timer = 0.0
	_hud.show_center("UI_GAME_OVER", "UI_RETRY_HINT")
	print("[FloorStage] 플레이어 쓰러짐")


# ---------------------------------------------------------------- 카메라

func _camera_center_x() -> float:
	return _camera.position.x


func _update_camera(delta: float) -> void:
	var left: float = _zone_left(_zone)
	var min_c: float = left + VIEW_W / 2.0
	var max_c: float = min_c
	if phase == Phase.GO and _zone + 1 < _zones.size():
		max_c = _zone_left(_zone + 1) + VIEW_W / 2.0
	var want: float = clampf(player.position.x, min_c, max_c)
	var cam_x: float = maxf(_camera.position.x, want) if phase == Phase.GO else want
	_camera.position = Vector2(roundf(cam_x), 180.0)
	# 플레이어는 화면 밖으로 못 나감
	player.move_bounds = Rect2(cam_x - VIEW_W / 2.0 + EDGE, _band.x,
			VIEW_W - EDGE * 2.0 + (VIEW_W if phase == Phase.GO else 0.0), _band.y - _band.x)
	# 화면 흔들림
	if _shake > 0.0:
		_camera.offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake)).round()
		_shake = maxf(0.0, _shake - float(_feel["shake_decay"]) * delta)
	else:
		_camera.offset = Vector2.ZERO


# ---------------------------------------------------------------- 손맛 (group "stage"로 호출됨)

func on_hit_landed(target: BeltActor, damage: int, crit: bool, hitstop: float, shake: float) -> void:
	_show_number(target, damage, crit, false)
	_hitstop(hitstop * (1.4 if crit else 1.0))
	_shake = maxf(_shake, shake * (1.5 if crit else 1.0))


func on_player_hit(target: BeltActor, damage: int) -> void:
	_show_number(target, damage, false, true)
	_hitstop(0.04)
	_shake = maxf(_shake, 2.0)


func _hitstop(seconds: float) -> void:
	if seconds <= 0.0:
		return
	Engine.time_scale = 0.05
	_hitstop_left = maxf(_hitstop_left, seconds)


func _show_number(target: BeltActor, amount: int, crit: bool, on_player: bool) -> void:
	var n: DamageNumber = _number_pool.acquire(true) as DamageNumber
	var pos: Vector2 = target.position + Vector2(randf_range(-6, 6), -62.0 - target.z)
	n.show_number(pos, amount, crit, on_player, float(_feel["damage_number_time"]), float(_feel["damage_number_rise"]))


func _recycle_numbers() -> void:
	for n: Node in _number_pool.active_nodes():
		if (n as DamageNumber).is_finished():
			_number_pool.release(n)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	GameState.in_battle = false
