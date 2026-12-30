class_name FloorStage
extends Node2D
## 층 하나. FloorPlan(기획서 4-1 20층 패턴)이 만든 설계도대로 구역·웨이브·보스를 진행.
## 구역마다 화면을 고정하고 웨이브를 차례로 내보냄 → 다 잡으면 "GO →" → 다음 구역 → 보스 구역.
## 파티(최대 5명): 리더 1명은 사람이 조작, 나머지는 AI. Tab/E로 리더 교체(쿨타임), 리더가 쓰러지면 자동 교체.
## 피해 계산(deal_hit / enemy_attack), 타격 멈춤·화면 흔들림·피해 숫자, 풀(몬스터 7 + 보스 1, 투사체 60,
## 이펙트 200, 피해 숫자 30, 장판 20 — 기획서 9-4), 시간 예약(schedule)도 여기서 처리.
## 층 번호: GameState.current_floor. 디버그 빌드에서는 [ ] 키로 층 이동, 명령줄 -- --floor=N.

enum Phase { FIGHT, WAVE_BREAK, GO, CLEAR, OVER }

const VIEW_W: float = Hud.FIELD_W   # 싸움 화면 너비 (2026-12-03 상태 화면을 위·아래 띠로 바꿔 다시 640px 전체)
const EDGE: float = 12.0
const MAX_MONSTERS: int = 7          # 기획서 9-4 (보스 1은 따로)
const MAX_DAMAGE_NUMBERS: int = 30
const MAX_PROJECTILES: int = 60
const MAX_FX: int = 200
const MAX_HAZARDS: int = 20
## 튜토리얼 힌트 문구의 %s 자리에 들어갈 키 (Input Map에서 이름을 읽음)
const HINT_KEYS: Dictionary = {
	"HINT_COMBO": ["attack_light"], "HINT_HEAVY": ["attack_heavy"], "HINT_JUMP": ["jump", "attack_light"],
	"HINT_DODGE": ["dodge"], "HINT_GUARD": ["guard"],
	"HINT_SKILL": ["skill_1", "skill_2", "skill_3", "skill_4", "ultimate"], "HINT_SWAP": ["swap_next", "swap_prev"],
	"HINT_SUPER_ARMOR": ["attack_heavy"], "HINT_ULT": ["ultimate"], "HINT_POTION": ["potion"],
}

@export var auto_waves: bool = true            # 테스트에서는 끄고 직접 몬스터를 놓음
@export var roster_override: Array = []        # 테스트용 출진 명단 (비어 있으면 tuning의 party.roster)
@export var floor_override: int = 0            # 테스트용 층 번호 (0이면 GameState.current_floor)
@export var fallback_level_override: int = 0   # 테스트용 파티 레벨 (0이면 tuning의 party.fallback_level)
@export var fallback_grade_override: String = ""  # 테스트용 파티 등급·장비 등급
@export var fallback_set: String = ""              # 테스트용: 이 신화 세트를 무기·방어구·반지 순으로 fallback_set_pieces부위 (plain = 세트 없는 신화 등급)
@export var fallback_set_pieces: int = 0
@export var fallback_opts: bool = false            # 테스트용: 파티 장비에 등급만큼 추가 옵션을 뽑아 붙임
@export var advance_override: Dictionary = {}       # 테스트용: 직업 → 전직 id (fallback 파티에만, 전직기획 v1)
@export var fallback_enh: int = 0                  # 테스트용: 파티 무기·방어구 강화 단계 (등급 상한까지)

var ground_accel: float = 0.0                  # 0보다 크면 미끄러운 바닥 (24층)
var incoming_damage_mult: float = 1.0          # 파티가 받는 피해 배율 (드래곤 도전 조건 미달, 기획서 3-6·8-2)
var challenge: Dictionary = {}                 # 드래곤 층: DifficultyRules.penalty() 결과
var potions_left: int = 0                      # 이번 층에 남은 포션 (tuning potion.per_floor)
var _potion_ready_at: float = 0.0
var _pause_menu: PauseMenu
var _campfires: Array[Campfire] = []
var _campfire_timer: float = 0.0
var _campfire_hinted: bool = false
var _ambush_hinted: bool = false   # 28층 눈더미 기습 안내는 한 번만
var _recruits: Array = []          # 23층 용병 후보 [{id, grade}]
var _event_gift: Dictionary = {}   # 3층 대장장이가 주는 장비 카드
var cages_freed: int = 0           # 34층 이번 판에 푼 포로 수
var floor_objects: Array[FloorObject] = []   # 층 전용 바닥 오브젝트 (독 웅덩이·함정·흔적)
var _object_timer: float = 0.0
var _pool_timer: float = 0.0
var _cart_timer: float = 0.0
var breakables: Array[Breakable] = []

var party: Array[Player] = []
var leader: Player
var boss: Boss
var phase: Phase = Phase.FIGHT
var band: Vector2 = Vector2(258, 344)
var depth_tolerance: float = 12.0
var plan: Dictionary = {}
var floor_num: int = 1

var _feel: Dictionary = {}
var _tuning: Dictionary = {}
var _zones: Array = []
var _zone: int = 0
var _wave: int = 0
var _pending: Array = []
var _spawn_side: int = 0   # enemy_spawn_sides에서 몇 번째 차례인지
var _phase_timer: float = 0.0
var _camera: Camera2D
var _actors: Node2D
var _effects: Node2D
var _ground_fx: Node2D
var _hud: Hud
var _monster_pool: ObjectPool
var _number_pool: ObjectPool
var _projectile_pool: ObjectPool
var _fx_pool: ObjectPool
var _hazard_pool: ObjectPool
var _shake: float = 0.0
var _hitstop_left: float = 0.0
var _clock: float = 0.0              # 게임 시간 (빠르게·멈춤 반영)
var _number_stack: Dictionary = {}   # 대상 id -> [마지막 숫자 시각, 쌓인 수] — 여러 번 맞으면 숫자를 위로 쌓음
var _scheduled: Array = []          # [남은 시간, Callable]
var _swap_ready_at: float = 0.0
var _game_time: float = 0.0
var _textures: Dictionary = {}
var _meta: Dictionary = {}
var _hints: Array = []
var _card_screen: CardScreen
var _coins_got: Array = []     # 이번 클리어로 받은 뽑기코인 [{type: coin, kind, amount}]
var rewards_done: bool = false # 보상을 다 받고 다음 행동 메뉴가 뜸 (측정 봇이 봄)
var auto_battle: bool = false
var floor_buffs: Dictionary = {}     # 이번 층에 쓴 사냥 소모품 {id: 효과 값} (Consumables.take_buffs)
var item_drops: Array[String] = []   # 이번 층에 주운 소모품 id
var _phoenix_used: bool = false
var _boss_started: bool = false           # 전멸 안내용: 보스가 나왔는지
var _golden_count: int = 0                 # 이 층에 나온 황금 몬스터 수 (tuning surprise)
var force_surprise: bool = false           # 점검용: auto_waves를 끈 층에서도 깜짝 보상 켜기
var _gold_at_start: int = 0
var _gold_bonus_done: bool = false
var _base_time_scale: float = 1.0
var _clear_info: Dictionary = {}
var _hint_timer: float = 0.0
var _gimmick: Dictionary = {}
var _gimmick_timer: float = 0.0
var _wind_left: float = 0.0
var _wind_dir: float = 0.0
var _weather: WeatherOverlay


func _ready() -> void:
	add_to_group("stage")
	randomize()
	_tuning = DataDB.get_tuning()
	_feel = _tuning["feel"]
	floor_num = _pick_floor()
	GameState.current_floor = floor_num
	GameState.in_battle = true
	plan = FloorPlan.build(floor_num)
	band = Vector2(float(_tuning["floor_band"][0]), float(_tuning["floor_band"][1]))
	depth_tolerance = float(_tuning.get("depth_tolerance", 12))
	_zones = plan["zones"]
	_meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprite_meta.json"))
	_preload_textures()

	var bg: StageBackground = StageBackground.new()
	add_child(bg)
	bg.build(plan["background"])
	_ground_fx = Node2D.new()
	_ground_fx.name = "GroundFx"
	add_child(_ground_fx)
	_actors = Node2D.new()
	_actors.name = "Actors"
	_actors.y_sort_enabled = true
	add_child(_actors)
	_effects = Node2D.new()
	_effects.name = "Effects"
	_effects.z_index = 50
	add_child(_effects)

	# 파티 (기획서 2-7: 최대 5명). 저장 데이터의 출진 명단, 없으면(테스트) tuning의 fallback
	var builds: Array = _party_builds()
	for i: int in builds.size():
		var p: Player = Player.new()
		p.setup(builds[i], i, self)
		# 처음 서는 자리: 줄(1·2·3열)마다 앞뒤를 나눔 (formation.rows.follow_x), 같은 줄은 위아래로 비켜 섬
		var row_x: float = float(_tuning["formation"]["rows"].get(str(p.row), {"follow_x": 0})["follow_x"])
		p.position = Vector2(float(_zones[0]["left"]) + 140.0 + row_x, (band.x + band.y) / 2.0 + [0, -20, 20, -34, 34, 0][i % 6])
		_actors.add_child(p)
		p.died.connect(_on_member_died)
		party.append(p)
	Achievements.on_sortie(party.size())
	_set_leader(party[0])
	_apply_synergy()
	_apply_item_buffs()
	SkillFx.preload_common()   # 이펙트 그림도 미리 (전투 중 끊김 방지)
	for p: Player in party:
		Skills.preload_sheets(p)

	# 오브젝트 풀: 층에 들어갈 때 미리 만들어 둠 (기획서 9-4)
	var make_monster: Callable = func() -> Node:
		var m: Monster = Monster.new()
		m.setup(self)
		m.died.connect(_on_monster_died)
		return m
	_monster_pool = ObjectPool.new(_actors, make_monster, MAX_MONSTERS)
	_number_pool = ObjectPool.new(_effects, func() -> Node: return DamageNumber.new(), MAX_DAMAGE_NUMBERS)
	_projectile_pool = ObjectPool.new(_actors, func() -> Node: return Projectile.new(), MAX_PROJECTILES)
	_fx_pool = ObjectPool.new(_effects, func() -> Node: return SkillFx.new(), MAX_FX)
	_hazard_pool = ObjectPool.new(_ground_fx, func() -> Node: return Hazard.new(), MAX_HAZARDS)
	if plan["boss_id"] != "":
		boss = Boss.new()
		boss.setup(self)
		boss.died.connect(_on_boss_died)
		_actors.add_child(boss)
		boss.deactivate()

	_camera = Camera2D.new()
	add_child(_camera)
	_hud = Hud.new()
	add_child(_hud)
	_hud.set_go_blink(float(_feel["go_blink"]))
	_hud.bind_party(party)
	_hud.member_clicked.connect(open_member_info)
	_hud.set_leader(leader)
	_hud.set_floor(floor_num)
	_hud.show_banner(tr("UI_FLOOR_TITLE") % [floor_num, tr("SCENE_F%d" % floor_num)], 2.5)
	_setup_hints()
	# 스테이지 유리한 직업 안내: 파티에 있는데 조작 중이 아니면 Tab으로 바꾸라고
	var fav: String = Synergy.favored_class(floor_num)
	if fav != "" and not leader.affinity_active and party.any(func(m: Player) -> bool: return m.class_id == fav):
		_hud.show_hint(tr("AFFINITY_HINT") % [tr("CLASS_" + fav.to_upper()), Hud.key_name("swap_next")])
	_setup_gimmick()
	_setup_campfires()
	_setup_breakables()
	_setup_treasure_map()
	_setup_bonus_chest()
	if not floor_buffs.is_empty():
		var names: Array[String] = []
		for id: String in floor_buffs:
			names.append(Consumables.item_name(id))
		_hud.show_hint(tr("ITEM_BUFFS_ON") % ", ".join(names))
	potions_left = int(_tuning["potion"]["per_floor"])
	AudioBus.music(AudioBus.battle_track(int(plan["sector"])))   # 섹터별 전투 음악
	_hud.set_potions(potions_left)

	_card_screen = CardScreen.new()
	add_child(_card_screen)
	_card_screen.menu_chosen.connect(_on_menu_chosen)
	_apply_speed()
	auto_battle = bool(GameState.run.get("auto", false)) and GameState.has_profile() and GameState.is_cleared(floor_num)
	_hud.set_run_state(GameState.run.get("speed", 1.0) > 1.0, auto_battle)

	print("[FloorStage] %d층 %s (%s) 배경 %s, 구역 %d개, 신규 몬 %s, 보스 %s, 파티 %d명" % [
		floor_num, plan["type"], plan["scene_ko"], plan["background"], _zones.size(), str(plan["new_monsters"]),
		plan["boss_id"] if plan["boss_id"] != "" else "-", party.size()])
	if auto_waves:
		_start_zone(0)
	else:
		phase = Phase.WAVE_BREAK
		_phase_timer = -INF


## 출진할 캐릭터 정보 목록
func _party_builds() -> Array:
	var out: Array = []
	var party_cfg: Dictionary = _tuning["party"]
	if roster_override.is_empty() and GameState.has_profile():
		for uid: Variant in GameState.profile["roster"]:
			var c: Dictionary = Collection.char_by_uid(int(uid))
			if not c.is_empty() and out.size() < int(party_cfg["max_members"]):
				out.append(Collection.member_build(c))
		if not out.is_empty():
			return out
	var roster: Array = roster_override if not roster_override.is_empty() else party_cfg["fallback_roster"]
	for id: String in roster:
		var cls: String = Collection.class_of(id)
		var g: String = fallback_grade_override if fallback_grade_override != "" else String(party_cfg["fallback_grade"])
		var lv: int = fallback_level_override if fallback_level_override > 0 else int(party_cfg["fallback_level"])
		var b: Dictionary = {"id": id, "class": cls, "sub": Collection.is_sub(id), "level": lv, "grade": g,
				"weapon": {"kind": _tuning["class_weapon"][cls], "grade": g, "enh": mini(fallback_enh, Grades.enhance_cap(g))},
				"armor": {"kind": _tuning["class_armor"][cls], "grade": g, "enh": mini(fallback_enh, Grades.enhance_cap(g))},
				"advance": String(advance_override.get(cls, "")) if not Collection.is_sub(id) else ""}
		if fallback_set != "":
			var mg: String = String(Mythic.cfg()["craft_grade"])
			for i: int in mini(fallback_set_pieces, Mythic.SLOTS.size()):
				var slot: String = Mythic.SLOTS[i]
				var set_id: String = "" if fallback_set == "plain" else fallback_set   # plain = 세트 없는 신화 등급 (비교용)
				b[slot] = {"kind": Mythic.kind_for(cls, slot), "grade": mg, "enh": 0, "set": set_id,
						"element": String(Mythic.cfg()["sets"].get(set_id, {}).get("ring_element", "")) if slot == "ring" else ""}
		if fallback_opts:
			for slot: String in Collection.SLOTS:
				if b.has(slot):
					EquipOptions.fill(b[slot])
		out.append(b)
	return out


func _pick_floor() -> int:
	var max_floor: int = int(_tuning["floors"].get("max_floor", 20))
	var f: int = floor_override if floor_override > 0 else GameState.current_floor
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--floor=") and GameState.current_floor <= 0:
			f = int(arg.trim_prefix("--floor="))
	return clampi(f if f > 0 else 1, 1, max_floor)


## 이 층에 나올 그림을 미리 불러 둠 (전투 중에 불러오지 않게)
func _preload_textures() -> void:
	for id: String in plan["pool"] + Array(_tuning["floors"]["intro_training"]) + Array(plan.get("guests", [])):
		texture(Monster.config_for(id)["texture"])
	if plan["boss_id"] != "":
		var b: Dictionary = _tuning["bosses"][plan["boss_id"]]
		texture(b["texture"])
		for ph: Array in b["phases"]:
			for p: Dictionary in ph:
				if p.has("monster"):
					texture(Monster.config_for(p["monster"])["texture"])
				if p.has("extra_monster"):
					texture(Monster.config_for(p["extra_monster"])["texture"])


func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(HdArt.path(path))   # 새 고해상도 그림이 있으면 그것
	return _textures[path]


func sprite_meta(key: String) -> Dictionary:
	return _meta.get(key, {})


func _setup_hints() -> void:
	_hints = []
	if plan["type"] == "intro":
		_hints = Array(_tuning["floors"].get("intro_hints", {}).get(str(floor_num), []))
	elif plan["type"] == "event":
		_hud.show_banner(tr("EVENT_F%d" % floor_num), 4.0)
	# 분기 결과에 따라 달라지는 층 (39층: 33층에서 영주를 믿었는지)
	for f: String in _tuning["floors"].get("branches", {}):
		var b: Variant = _tuning["floors"]["branches"][f]
		if b is Dictionary and b.has("echo_floor") and int(b["echo_floor"]) == floor_num:
			_hud.show_banner(tr("EVENT_F%d_%s" % [floor_num, GameState.get_flag(String(b["flag"])).to_upper()]), 4.0)


# ---------------------------------------------------------------- 층 기믹 (섹터 2: 눈보라·빙판·눈사태·고드름·강풍)

func _setup_gimmick() -> void:
	_gimmick = _tuning["floors"].get("gimmicks", {}).get(str(floor_num), {})
	var weather: Dictionary = _tuning["floors"].get("weather", {}).get(str(plan["sector"]), {})
	if not weather.is_empty() or String(_gimmick.get("kind", "")) in ["blizzard", "wind"]:
		_weather = WeatherOverlay.new()
		add_child(_weather)
		var w: Dictionary = weather.duplicate()
		if String(_gimmick.get("kind", "")) == "blizzard":
			w["fog"] = _gimmick.get("fog", 0.7)
			w["clear_radius"] = _gimmick.get("clear_radius", 150)
			w["snow"] = true
		_weather.setup(w)
	if _gimmick.is_empty():
		return
	var kind: String = String(_gimmick["kind"])
	if kind == "slippery":
		ground_accel = float(_gimmick["accel"])
	_gimmick_timer = _next_gimmick_delay() + 2.0
	_hud.show_hint(tr("GIMMICK_" + kind.to_upper()))
	print("[FloorStage] 층 기믹: %s" % kind)


func _next_gimmick_delay() -> float:
	var every: Array = _gimmick.get("every", [6.0, 9.0])
	return randf_range(float(every[0]), float(every[1]))


func _update_gimmick(delta: float) -> void:
	if _weather != null and leader != null and _camera != null:
		_weather.center = leader.position - Vector2(_camera.position.x - VIEW_W / 2.0 - Hud.FIELD_X, Hud.FIELD_SHIFT_Y) + Vector2(0, -24.0 - leader.z)   # 화면 좌표 (카메라가 아래로 FIELD_SHIFT_Y)
	if _wind_left > 0.0:
		_wind_left -= delta
		for p: Player in allies():
			if not p.is_invulnerable():
				p.position.x += float(_gimmick["push"]) * _wind_dir * delta
		if _weather != null:
			_weather.wind = _wind_dir if _wind_left > 0.0 else 0.0
	if _gimmick.is_empty() or not _gimmick.has("every") or phase != Phase.FIGHT or allies().is_empty():
		return
	_gimmick_timer -= delta
	if _gimmick_timer > 0.0:
		return
	_gimmick_timer = _next_gimmick_delay()
	var warn: float = float(_gimmick.get("warn", 1.0))
	var left: float = _camera.position.x - VIEW_W / 2.0
	match String(_gimmick["kind"]):
		"avalanche":
			# 아군 한 명이 서 있는 깊이 줄을 화면 끝에서 끝까지 휩쓺
			var y: float = allies().pick_random().position.y
			var w: float = float(_gimmick["width"])
			var from_x: float = left if randf() < 0.5 else left + VIEW_W
			spawn_fx({"kind": "tele_rect", "pos": Vector2(left, y), "rect": Rect2(0, -w, VIEW_W, w * 2.0), "color": Color(0.9, 0.95, 1), "life": warn})
			_hud.show_hint(tr("GIMMICK_AVALANCHE_WARN"))
			AudioBus.sfx("avalanche")
			schedule(warn, func() -> void:
				spawn_fx({"kind": "tele_rect", "pos": Vector2(left, y), "rect": Rect2(0, -w, VIEW_W, w * 2.0), "color": Color(1, 1, 1), "life": 0.35, "solid": true})
				add_shake(4.0)
				for p: Player in allies():
					if absf(p.position.y - y) <= w:
						_environment_hit(p, float(_gimmick["damage"]), from_x, _gimmick.get("knockdown", false), []))
		"icicles":
			var targets: Array[Player] = allies()
			targets.shuffle()
			var r: float = float(_gimmick["radius"])
			for i: int in mini(int(_gimmick["count"]), targets.size()):
				var spot: Vector2 = targets[i].position + Vector2(randf_range(-10, 10), randf_range(-4, 4))
				spawn_fx({"kind": "telegraph", "pos": spot, "radius": r, "color": Color(0.7, 0.9, 1), "life": warn})
				schedule(warn, func() -> void:
					spawn_fx({"kind": "pillar", "pos": spot, "radius": r * 0.5, "color": Color(0.8, 0.95, 1), "life": 0.25})
					for p: Player in allies():
						if in_ellipse(p.position, spot, r):
							_environment_hit(p, float(_gimmick["damage"]), spot.x, false, _gimmick.get("status", [])))
		"wind":
			_wind_dir = -1.0 if randf() < 0.5 else 1.0
			_wind_left = float(_gimmick["duration"])
			_hud.show_hint(tr("GIMMICK_WIND_LEFT" if _wind_dir < 0.0 else "GIMMICK_WIND_RIGHT"))


## 지형 피해 (몬스터가 아닌 것): 최대 HP 비율
func _environment_hit(p: Player, ratio: float, from_x: float, knockdown: bool, st: Array, element: String = "ice") -> void:
	if p.is_dead or p.is_invulnerable():
		return
	var hp_before: int = p.hp
	p.receive_hit({"damage": maxi(1, roundi(float(p.max_hp) * ratio)), "element": element, "from_x": from_x, "attacker": null,
			"knockback": 120.0 * signf(p.position.x - from_x), "knockdown": knockdown, "stagger": 40.0})
	if st.size() >= 2 and p.hp < hp_before and not p.is_dead:
		p.status.apply(st[0], int(st[1]))


## 테스트용: 몬스터 하나를 바로 꺼내 놓음
func spawn_monster_at(pos: Vector2, hp_override: int = 0, id: String = "1") -> Monster:
	var m: Monster = _monster_pool.acquire() as Monster
	if m == null:
		return null
	m.spawn(id, pos, floor_num)
	if hp_override > 0:
		m.max_hp = hp_override
		m.hp = hp_override
	return m


# ---------------------------------------------------------------- 파티·리더

## 유리한 직업 캐릭터가 살아 있고 지금 리더가 아니면 그 캐릭터로 바꿈 (테스트 봇용 — 사람이 Tab을 누르는 것과 같음)
func lead_favored() -> void:
	if leader == null or leader.affinity_active:
		return
	var fav: String = Synergy.favored_class(floor_num)
	for m: Player in party:
		if m.class_id == fav and not m.is_dead and m != leader:
			_set_leader(m)
			return


func _set_leader(p: Player) -> void:
	if leader != null:
		leader.controlled = false
		leader.queue_redraw()
	leader = p
	if p != null:
		p.controlled = true
		p.queue_redraw()
	# 스테이지 유리한 직업 (2026-12-06): 그 직업을 조작할 때만 피해·쿨타임 보너스
	var fav: String = Synergy.favored_class(floor_num)
	for m: Player in party:
		m.affinity_active = m == p and fav != "" and m.class_id == fav
	if _hud != null:
		_hud.set_leader(p)
		if p != null and p.affinity_active and _hud.has_method("show_affinity"):
			_hud.show_affinity(tr("CLASS_" + fav.to_upper()))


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
	if alive.is_empty() and floor_buffs.has("phoenix_feather") and not _phoenix_used:
		# 불사조 깃털: 이 층에서 한 번, 모두 HP 일부로 되살아남
		_phoenix_used = true
		for p: Player in party:
			p.revive(float(floor_buffs["phoenix_feather"]) / 100.0)
			spawn_fx({"kind": "ring", "pos": p.position, "radius": 36.0, "color": Color(1.0, 0.55, 0.2), "life": 0.6})
		_hud.show_banner(tr("ITEM_PHOENIX_USED"), 3.0)
		AudioBus.sfx("level_up")
		print("[FloorStage] 불사조 깃털: 파티 부활")
		_set_leader(party[0])
		return
	if alive.is_empty():
		phase = Phase.OVER
		_phase_timer = 0.0
		AudioBus.music("")
		AudioBus.sfx("wipe")
		print("[FloorStage] 파티 전멸")
		GameState.in_battle = false
		if GameState.has_profile():
			GameState.add_retry(floor_num)   # 재도전 보정 (처음 깨기 전만)
			_hud.show_center("UI_GAME_OVER", "")
			var was_auto: bool = auto_battle
			_end_repeat("RESULT_STOP_WIPED" if was_auto else "")
			var notes: Array = wipe_notes()
			schedule(1.0, func() -> void: _card_screen.show_menu(tr("UI_GAME_OVER"), ["retry", "lobby"], {}, notes))
		else:
			_hud.show_center("UI_GAME_OVER", "UI_RETRY_HINT")
	elif actor == leader:
		_set_leader(alive[0])   # 리더가 쓰러지면 다음 사람이 바로 이어받음 (쿨타임 없음)


## 전멸 화면 안내 두 줄 (2026-12-09 사용자 요청 '진 이유 보여주기'): [얼마나 왔는지 · 재도전 보정, 다음에 해 볼 것]
func wipe_notes() -> Array:
	var line1: String = ""
	if _boss_started and boss != null and not boss.is_dead and boss.max_hp > 0:
		line1 = tr("WIPE_BOSS_HP") % maxi(1, roundi(100.0 * float(boss.hp) / float(boss.max_hp)))
	else:
		line1 = tr("WIPE_ZONE") % [_zone + 1, _zones.size()]
	var ra: Dictionary = _tuning["balance"].get("retry_assist", {})
	var step: float = float(ra.get("boss_hp_step", 0.0))
	if GameState.has_profile() and not GameState.is_cleared(floor_num) and step > 0.0 \
			and Combat.retry_assist_mult(floor_num) > float(ra.get("boss_hp_min", 0.0)) + 0.001:
		line1 += "  ·  " + tr("WIPE_ASSIST") % roundi(step * 100.0)
	return [line1, wipe_tip()]


## 다음에 해 볼 것 한 가지 (앞에 있을수록 먼저)
func wipe_tip() -> String:
	if not challenge.is_empty() and not bool(challenge["check"]["all_ok"]):
		return tr("WIPE_TIP_REQ")
	if GameState.has_profile():
		for c: Dictionary in GameState.profile.get("chars", []):
			for row: Dictionary in Advance.branches(c):
				if Advance.can_advance(c, String(row["id"])) == "":
					return tr("WIPE_TIP_ADVANCE")
		var want: String = DifficultyRules.expected_grade(floor_num)
		for p: Player in party:
			if not p.is_sub and Grades.step(p.grade) < Grades.step(want):
				return tr("WIPE_TIP_GRADE") % want
		if Consumables.count(Consumables.STONE) > 0:
			return tr("WIPE_TIP_ENHANCE") % Consumables.count(Consumables.STONE)
	if potions_left > 0:
		return tr("WIPE_TIP_POTION") % [potions_left, Hud.key_name("potion")]
	return tr("WIPE_TIP_FARM")


# ---------------------------------------------------------------- 구역·웨이브·보스

func _zone_left(i: int) -> float:
	return float(_zones[i]["left"])


func _start_zone(i: int) -> void:
	_zone = i
	_wave = 0
	if _zones[i]["waves"].is_empty() and _zones[i]["boss"]:
		_start_boss()
	else:
		_start_wave()


func _start_wave() -> void:
	var waves: Array = _zones[_zone]["waves"]
	_pending = _scaled_wave(waves[_wave])
	phase = Phase.FIGHT
	_hud.set_wave(_zone + 1, _zones.size(), _wave + 1, waves.size())
	print("[FloorStage] 구역 %d 웨이브 %d: %s" % [_zone + 1, _wave + 1, ", ".join(_pending.map(func(e: Dictionary) -> String:
		return ("정예" if e.get("elite", false) else "") + "#" + String(e["id"])))])


## 파티가 5명보다 적으면 웨이브 마리 수를 줄임 (훈련 대상은 그대로)
func _scaled_wave(wave: Array) -> Array:
	var cfg: Dictionary = _tuning["floors"].get("party_wave_scale", {})
	if cfg.is_empty():
		return wave.duplicate()
	var f: float = clampf((float(party.size()) + float(cfg["plus"])) / float(cfg["divisor"]), float(cfg["min"]), 1.0)
	var normal: Array = []
	var training: Array = []
	for e: Dictionary in wave:
		(training if e.get("training", false) else normal).append(e)
	var keep: int = maxi(1, roundi(normal.size() * f))
	return normal.slice(0, keep) + training


func _start_boss() -> void:
	phase = Phase.FIGHT
	_boss_started = true
	_pending = []
	var left: float = _zone_left(_zone)
	boss.spawn_boss(plan["boss_id"], Vector2(left + VIEW_W - 110.0, (band.x + band.y) / 2.0), floor_num)
	boss.set_facing(-1)
	_apply_challenge()
	_hud.set_boss(boss, tr("BOSS_" + String(plan["boss_id"]).to_upper()))
	AudioBus.music("dragon" if plan["type"] == "dragon" else "boss")   # 드래곤 전용 음악
	AudioBus.sfx("boss_phase")
	if not boss.parts.is_empty():
		_hud.show_hint(tr("PART_HINT"))
	var assist: float = Combat.retry_assist_mult(floor_num)
	if assist < 1.0:
		_hud.show_hint(tr("RETRY_ASSIST_HINT") % roundi((1.0 - assist) * 100.0))
		print("[FloorStage] 재도전 보정: 보스 HP ×%.2f" % assist)
	_hud.set_wave(_zone + 1, _zones.size(), 1, 1)
	add_shake(5.0)


## 보스 부위가 부서짐 (Boss._break_part가 부름)
func on_part_broken(_b: Boss, pt: Dictionary) -> void:
	_hud.show_banner(tr("PART_BROKEN") % tr("PART_" + String(pt["id"]).to_upper()), 3.0)
	AudioBus.sfx("guard_break")
	_hitstop(0.12)


## 직업 시너지 (기획서 2-7): 같은 직업 수만큼 그 직업 쿨타임 감소, 모두 다르면 속성 피해 감소
func _apply_synergy() -> void:
	var classes: Array = []
	for p: Player in party:
		classes.append(p.class_id)
	var syn: Dictionary = Synergy.compute(classes)
	for p: Player in party:
		p.cooldown_mult *= float(syn["cooldown"].get(p.class_id, 1.0))
		p.element_taken_mult = float(syn["element_taken"])
		p.apply_team(syn["team"])
	# 전직 패시브 파티 효과 (워로드 지휘관: 주는 피해, 타임 위버 흐름 조율: 쿨타임)
	for src: Player in party:
		var ap: Dictionary = src.adv_passive
		if ap.has("party_damage"):
			var v: float = float(ap["party_damage_leader"]) if src == party[0] and ap.has("party_damage_leader") else float(ap["party_damage"])
			for p: Player in party:
				p.party_damage_bonus += v
		if ap.has("party_cooldown"):
			for p: Player in party:
				p.cooldown_mult *= 1.0 - float(ap["party_cooldown"])
	if not syn["lines"].is_empty():
		print("[FloorStage] 시너지: %s" % ", ".join(syn["lines"]))


## 소모품 사냥 아이템 (다음 층 한 번): 분노의 물약 주는 피해 +, 철벽의 물약 받는 피해 -, 황금 부적 시작 금화 기억
func _apply_item_buffs() -> void:
	floor_buffs = Consumables.take_buffs()
	_gold_at_start = int(GameState.profile.get("gold", 0)) if GameState.has_profile() else 0
	for p: Player in party:
		if floor_buffs.has("rage_potion"):
			p.party_damage_bonus += float(floor_buffs["rage_potion"]) / 100.0
		if floor_buffs.has("iron_potion"):
			p.item_taken_mult = 1.0 - float(floor_buffs["iron_potion"]) / 100.0
	if not floor_buffs.is_empty():
		print("[FloorStage] 사냥 아이템: %s" % str(floor_buffs))


## 깜짝 보상: 가끔 행운 상자 (tuning surprise.bonus_chest_*, 2026-12-09 반복 지루함 줄이기). 자리는 매번 다름
func _setup_bonus_chest() -> void:
	var cfg: Dictionary = _tuning.get("surprise", {})
	if not _surprise_on() or cfg.is_empty() or not plan["type"] in Array(_tuning["breakables"]["floor_types"]):
		return
	if randf() >= float(cfg.get("bonus_chest_chance", 0.0)):
		return
	var zones: Array[int] = []
	for i: int in _zones.size():
		if not _zones[i]["boss"]:
			zones.append(i)
	if zones.is_empty():
		return
	var z: int = zones[randi() % zones.size()]
	var b: Breakable = Breakable.new()
	b.setup(self, String(cfg.get("bonus_chest_kind", "crate_gold")), Vector2(_zone_left(z) + randf_range(180.0, 440.0), lerpf(band.x, band.y, randf_range(0.2, 0.8))))
	_actors.add_child(b)
	b.smashed.connect(_on_smashed)
	breakables.append(b)
	schedule(2.6, func() -> void: _hud.show_hint(tr("SURPRISE_CHEST")))
	print("[FloorStage] 깜짝 보상: 행운 상자 (구역 %d)" % (z + 1))


## 보물 지도: 보스 구역이 아닌 첫 구역에 황금 보물상자 1개
func _setup_treasure_map() -> void:
	if not floor_buffs.has("treasure_map"):
		return
	var z: int = 0
	for i: int in _zones.size():
		if not _zones[i]["boss"]:
			z = i
			break
	for n: int in int(floor_buffs["treasure_map"]):
		var b: Breakable = Breakable.new()
		b.setup(self, "crate_gold", Vector2(_zone_left(z) + 260.0 + 40.0 * n, lerpf(band.x, band.y, 0.5)))
		_actors.add_child(b)
		b.smashed.connect(_on_smashed)
		breakables.append(b)


## 사냥 드롭: 나오면 개수에 더하고 화면에 알림 (행운의 클로버면 확률 ×값)
func _item_drop(source: String, at: Node2D) -> void:
	if not GameState.has_profile():
		return
	var id: String = Consumables.roll_drop(source, float(floor_buffs.get("lucky_clover", 1.0)))
	if id == "":
		return
	item_drops.append(id)
	GameState.run["results"] = GameState.run.get("results", [])
	GameState.run["results"].append({"type": "material", "id": id, "amount": 1, "grade": "C"})
	if at != null:
		spawn_fx({"kind": "ring", "pos": at.position, "radius": 26.0, "color": Color(0.6, 1.0, 0.8), "life": 0.45})
	_hud.show_hint(tr("ITEM_DROP") % Consumables.item_name(id))
	AudioBus.sfx("gold")
	print("[FloorStage] 아이템 드롭 (%s): %s" % [source, id])


## 드래곤 도전 조건 (기획서 3-6, 8-3): 출진한 파티로 확인하고 미달이면 보호막·받는 피해 증가
func _apply_challenge() -> void:
	challenge = {}
	incoming_damage_mult = 1.0
	if plan["type"] != "dragon":
		return
	var members: Array = []
	for p: Player in party:
		members.append({"class": p.class_id, "grade": p.grade, "sub": p.is_sub})
	challenge = DifficultyRules.penalty(floor_num, members)
	boss.shield_active = bool(challenge["shield"])
	incoming_damage_mult = 1.0 + float(challenge["damage_taken"])
	var c: Dictionary = challenge["check"]
	print("[FloorStage] 드래곤 도전 조건 (%s): %s → %s, 보호막 %s, 받는 피해 ×%.2f" % [DifficultyRules.key(),
			DifficultyRules.requirement_text(floor_num), "충족" if c["all_ok"] else "미달", str(boss.shield_active), incoming_damage_mult])
	if not c["all_ok"] and GameState.has_profile():
		Shop.ensure_needed(floor_num)   # 조건 미달: 상점에 그 직업·등급을 진열 (운에 막히지 않게)
	if not c["all_ok"]:
		var text: String = tr("REQ_UNMET_DAMAGE") % roundi(float(challenge["damage_taken"]) * 100.0)
		if boss.shield_active:
			text = tr("REQ_UNMET_SHIELD") + "  " + text
		_hud.show_banner(text, 4.0)


func _process(delta: float) -> void:
	for id: String in Achievements.take_pending():   # 업적 알림 (기획서 9-8)
		_hud.show_banner(tr("ACH_UNLOCKED") % Achievements.title(id), 3.0)
		AudioBus.sfx("level_up")
	_phase_timer += delta
	_clock += delta
	if _hitstop_left > 0.0:
		_hitstop_left -= delta / maxf(Engine.time_scale, 0.001)
		if _hitstop_left <= 0.0:
			_hitstop_left = 0.0
			Engine.time_scale = _base_time_scale
	if phase in [Phase.FIGHT, Phase.WAVE_BREAK, Phase.GO]:
		if Input.is_action_just_pressed("speed_toggle"):
			GameState.run["speed"] = 1.0 if float(GameState.run.get("speed", 1.0)) > 1.0 else float(_tuning["speed"]["fast"])
			_apply_speed()
			_hud.set_run_state(GameState.run["speed"] > 1.0, auto_battle)
		if Input.is_action_just_pressed("auto_toggle"):
			if GameState.has_profile() and GameState.is_cleared(floor_num):
				auto_battle = not auto_battle
				GameState.run["auto"] = auto_battle
			else:
				_hud.show_hint(tr("UI_AUTO_LOCKED"))
			_hud.set_run_state(float(GameState.run.get("speed", 1.0)) > 1.0, auto_battle)
		if GameInput.just("swap_next"):
			_swap_leader(1)
		elif GameInput.just("swap_prev"):
			_swap_leader(-1)
		if GameInput.just("potion") and not auto_battle:
			use_potion(leader)
		elif auto_battle and leader != null and not leader.is_dead \
				and float(leader.hp) / float(leader.max_hp) < float(_tuning["potion"]["auto_hp_below"]):
			use_potion(leader)
	_update_hints(delta)

	match phase:
		Phase.FIGHT:
			_spawn_pending()
			var boss_alive: bool = boss != null and boss.state != Monster.State.INACTIVE and not boss.is_dead
			if _pending.is_empty() and _monster_pool.active_count() == 0 and not boss_alive and _boss_done_or_none():
				_on_wave_cleared()
		Phase.WAVE_BREAK:
			if _phase_timer >= float(_tuning["floors"]["wave_delay"]):
				_wave += 1
				_start_wave()
		Phase.GO:
			if _zone + 1 < _zones.size() and _camera.position.x >= _zone_left(_zone + 1) + VIEW_W / 2.0 - 1.0:
				_hud.show_go(false)
				_start_zone(_zone + 1)
		Phase.CLEAR:
			if not GameState.has_profile() and _phase_timer > 1.5 and Input.is_action_just_pressed("attack_light"):
				_goto_floor(floor_num + 1 if floor_num < int(_tuning["floors"].get("max_floor", 20)) else 1)
		Phase.OVER:
			if not GameState.has_profile() and _phase_timer > 1.0 and Input.is_action_just_pressed("attack_light"):
				_goto_floor(floor_num)

	_recycle()
	_update_camera(delta)
	_hud.set_swap_ready(maxf(0.0, _swap_ready_at - _game_time))


## 보스 구역이면 보스가 쓰러졌는지, 아니면 늘 true
func _boss_done_or_none() -> bool:
	if not _zones[_zone]["boss"]:
		return true
	return boss != null and boss.is_dead


## 포션 (기획서 9-5): 층마다 정해진 개수, 쓴 캐릭터의 최대 HP 비율만큼 회복. 돌려줌: 썼는지
func use_potion(p: Player) -> bool:
	var cfg: Dictionary = _tuning["potion"]
	if p == null or p.is_dead or potions_left <= 0 or _game_time < _potion_ready_at or p.hp >= p.max_hp:
		return false
	potions_left -= 1
	_potion_ready_at = _game_time + float(cfg["cooldown"])
	p.heal(maxi(1, roundi(float(p.max_hp) * float(cfg["heal_ratio"]))))
	spawn_fx({"kind": "ring", "pos": p.position, "radius": 26.0, "color": Color(0.5, 1, 0.6), "life": 0.4})
	_hud.set_potions(potions_left)
	AudioBus.sfx("potion")
	print("[FloorStage] 포션 사용 (%s) 남은 %d" % [p.class_id, potions_left])
	return true


## 일시정지 (기획서 9-5 Esc): 싸우는 동안만. 카드·결과 화면에서는 열지 않음
func open_pause() -> void:
	if _pause_menu != null or phase not in [Phase.FIGHT, Phase.WAVE_BREAK, Phase.GO]:
		return
	_pause_menu = PauseMenu.new()
	_pause_menu.party = party
	add_child(_pause_menu)
	AudioBus.sfx("pause")
	_hud.set_banner_hidden(true)   # 긴 배너(영어 두 줄)가 일시정지 메뉴와 겹치지 않게
	_pause_menu.closed.connect(func() -> void:
		_pause_menu = null
		_hud.set_banner_hidden(false)
		_hud.refresh_keys())
	_pause_menu.retreat.connect(_retreat)


## 직업 정보·장비 창 (2026-12-03 UI 2단계): 아래 띠의 동료 칸을 누르면. 일시정지와 같은 때만, 여는 동안 멈춤
var _member_info: MemberInfo


func open_member_info(i: int) -> void:
	if _member_info != null or _pause_menu != null or phase not in [Phase.FIGHT, Phase.WAVE_BREAK, Phase.GO]:
		return
	_member_info = MemberInfo.new()
	_member_info.setup(party, i)
	add_child(_member_info)
	_hud.set_banner_hidden(true)
	_member_info.closed.connect(func() -> void:
		_member_info = null
		_hud.set_banner_hidden(false))


## 일시정지 메뉴에서 '로비로 돌아가기': 이 층 진행은 사라짐 (전투 중에는 저장하지 않으니 남는 것 없음)
func _retreat(to_title: bool) -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	GameState.in_battle = false
	GameState.run["repeat_left"] = 1   # 반복 멈춤 (0은 무한 반복)
	print("[FloorStage] 후퇴 → %s" % ("타이틀" if to_title else "로비"))
	if to_title:
		get_tree().change_scene_to_file("res://scenes/ui/title.tscn")
	elif GameState.has_profile():
		get_tree().change_scene_to_file("res://scenes/ui/lobby.tscn")
	else:
		_goto_floor(floor_num)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not event.is_echo():
		open_pause()
		get_viewport().set_input_as_handled()
		return
	# 디버그: [ ] 로 이전·다음 층
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo:
		var key: Key = (event as InputEventKey).physical_keycode
		if key == KEY_BRACKETRIGHT:
			_goto_floor(mini(floor_num + 1, int(_tuning["floors"].get("max_floor", 20))))
		elif key == KEY_BRACKETLEFT:
			_goto_floor(maxi(floor_num - 1, 1))


## 전투 속도 (기획서 3-5, 9-4): 빠름이면 게임 시간 2배 + 물리 계산도 2배로 나눔
func _apply_speed() -> void:
	var fast: bool = float(GameState.run.get("speed", 1.0)) > 1.0
	_base_time_scale = float(GameState.run.get("speed", 1.0))
	Engine.physics_ticks_per_second = int(_tuning["speed"]["physics_ticks_fast"]) if fast else 60
	if _hitstop_left <= 0.0:
		Engine.time_scale = _base_time_scale


func _goto_floor(n: int) -> void:
	Engine.time_scale = 1.0
	GameState.current_floor = n
	get_tree().reload_current_scene()


func _physics_process(delta: float) -> void:
	_game_time += delta
	_update_gimmick(delta)
	_update_campfires(delta)
	_update_floor_objects(delta)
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
	while not _pending.is_empty():
		var m: Monster = _monster_pool.acquire() as Monster
		if m == null:
			return   # 동시 상한(7)에 걸리면 앞 몬스터가 줄 때까지 기다림 (기획서 9-4)
		var e: Dictionary = _pending.pop_front()
		var left: float = _zone_left(_zone)
		# 적이 나오는 쪽은 tuning enemy_spawn_sides (기본 오른쪽만 → 파티와 화면 가운데서 맞붙음)
		var sides: Array = _tuning.get("enemy_spawn_sides", [1, -1])
		var side: int = int(sides[_spawn_side % sides.size()])
		_spawn_side += 1
		var x: float = left - 14.0 if side < 0 else left + VIEW_W + 14.0
		if Monster.config_for(e["id"]).has("dormant"):
			x = left + randf_range(VIEW_W * 0.45, VIEW_W - 60.0)   # 석상은 화면 안에 미리 서 있음
		var golden: bool = _roll_golden(e)
		m.spawn(e["id"], Vector2(x, randf_range(band.x, band.y)), floor_num,
				{"elite": e.get("elite", false), "training": e.get("training", false), "golden": golden})
		if golden:
			_hud.show_hint(tr("SURPRISE_GOLDEN"))
			AudioBus.sfx("gold")
			print("[FloorStage] 깜짝 보상: 황금 몬스터 #%s" % e["id"])


## 깜짝 보상은 실제 플레이(저장 있음 + 웨이브 자동)에서만 — 점검 층(auto_waves 끔)이 운에 흔들리지 않게
func _surprise_on() -> bool:
	return GameState.has_profile() and (auto_waves or force_surprise)


## 일반 몬스터가 가끔 황금 몬스터로 (층마다 최대 golden_max_per_floor)
func _roll_golden(e: Dictionary) -> bool:
	var cfg: Dictionary = _tuning.get("surprise", {})
	if not _surprise_on() or cfg.is_empty() or e.get("elite", false) or e.get("training", false):
		return false
	if _golden_count >= int(cfg.get("golden_max_per_floor", 1)) or randf() >= float(cfg.get("golden_chance", 0.0)):
		return false
	_golden_count += 1
	return true


## 보스 소환 (풀에 자리가 있을 때만)
func summon_monsters(by: Node2D, id: String, count: int, extra_id: String = "") -> void:
	var ids: Array[String] = []
	for i: int in count:
		ids.append(id)
	if extra_id != "":
		ids.append(extra_id)
	for mid: String in ids:
		var m: Monster = _monster_pool.acquire() as Monster
		if m == null:
			return
		var es: int = int(_tuning.get("battle_line", {}).get("enemy_side", 0))
		var side: float = float(es) if es != 0 else (-1.0 if randf() < 0.5 else 1.0)   # 2026-12-06: 보스 오른쪽(아군 반대편)에
		m.spawn(mid, Vector2(by.position.x + side * randf_range(40, 90), clampf(by.position.y + randf_range(-30, 30), band.x, band.y)), floor_num)
		spawn_fx({"kind": "burst", "pos": m.position, "radius": 16.0, "color": Color(0.9, 0.8, 0.5), "life": 0.3})


## 슬라임 분열: 죽은 자리에 작은 개체
func split_monster(from: Monster, count: int) -> void:
	for i: int in count:
		var m: Monster = _monster_pool.acquire() as Monster
		if m == null:
			return
		m.spawn(from.monster_id, from.position + Vector2((i * 2 - 1) * 14.0, randf_range(-6, 6)), floor_num, {"hp_mult": 0.35})
		m._scale = 0.65
		m._apply_look(Monster.config_for(from.monster_id)["texture"], Monster.config_for(from.monster_id)["hurtbox"])
		m._split_done = true


func _on_wave_cleared() -> void:
	var waves: Array = _zones[_zone]["waves"]
	_phase_timer = 0.0
	if _wave + 1 < waves.size():
		phase = Phase.WAVE_BREAK
	elif _zones[_zone]["boss"] and not _boss_done_or_none():
		_start_boss()
	elif _zone + 1 < _zones.size():
		phase = Phase.GO
		_hud.show_go(true)
		AudioBus.sfx("go")
		print("[FloorStage] 구역 %d 클리어 → GO" % (_zone + 1))
	else:
		phase = Phase.CLEAR
		GameState.in_battle = false
		AudioBus.music("")
		AudioBus.sfx("floor_clear")
		for p: Player in allies():
			p.celebrate()
		print("[FloorStage] 층 클리어")
		if GameState.has_profile():
			_hud.show_center("UI_STAGE_CLEAR", "", [floor_num])
			schedule(1.2, _show_rewards)
		else:
			_hud.show_center("UI_STAGE_CLEAR", "UI_NEXT_FLOOR_HINT", [floor_num])


func _on_monster_died(actor: BeltActor) -> void:
	var m: Monster = actor as Monster
	if m != null and not m.is_training:
		_item_drop("elite" if m.is_elite else "monster", m)
	if m != null and m.is_golden:
		_golden_reward(m)
	_monster_pool.release(actor)
	AudioBus.sfx("enemy_die")


## 황금 몬스터 보상: 금화 + 아이템 드롭 몇 번 더 (정예 확률로)
func _golden_reward(m: Monster) -> void:
	var cfg: Dictionary = _tuning["surprise"]
	var g: int = int(cfg.get("golden_gold_base", 0)) + int(cfg.get("golden_gold_per_floor", 0)) * floor_num
	GameState.profile["gold"] = int(GameState.profile["gold"]) + g
	show_number(m, g, "gold")
	for i: int in int(cfg.get("golden_drop_rolls", 0)):
		_item_drop("elite", m)
	spawn_fx({"kind": "ring", "pos": m.position, "radius": 44.0, "color": Color(1.0, 0.85, 0.3), "life": 0.5})
	spawn_fx({"kind": "burst", "pos": m.position, "radius": 30.0, "color": Color(1.0, 0.9, 0.4), "life": 0.4})
	add_shake(2.0)
	AudioBus.sfx("level_up")
	print("[FloorStage] 황금 몬스터 처치 → 금화 %d" % g)


func _on_boss_died(_actor: BeltActor) -> void:
	Achievements.on_boss_killed(boss.boss_id)
	_item_drop("boss", boss)
	# 보스가 쓰러지면 남은 소환수도 함께 쓰러짐
	for n: Node in _monster_pool.active_nodes():
		var m: Monster = n as Monster
		if not m.is_dead:
			m.receive_hit({"damage": 999999, "from_x": m.position.x - 1.0, "knockback": 60.0, "stagger": 99.0})
	boss.deactivate()
	_hud.set_boss(null, "")
	AudioBus.sfx("boss_die")
	AudioBus.music(AudioBus.battle_track(int(plan["sector"])))


func _update_hints(delta: float) -> void:
	if _hints.is_empty() or phase == Phase.CLEAR:
		return
	_hint_timer -= delta
	if _hint_timer <= 0.0:
		_hint_timer = 4.0
		var key: String = _hints.pop_front()
		var names: Array = []
		for action: String in HINT_KEYS.get(key, []):
			names.append(Hud.key_name(action))
		_hud.show_hint(tr(key) % names if not names.is_empty() else tr(key))


# ---------------------------------------------------------------- 적 찾기

func enemies() -> Array[Node2D]:
	var out: Array[Node2D] = []
	for n: Node in _monster_pool.active_nodes():
		var m: Monster = n as Monster
		if not m.is_dead and m.state != Monster.State.INACTIVE:
			out.append(m)
	if boss != null and not boss.is_dead and boss.state != Monster.State.INACTIVE and boss.z < 40.0:
		out.append(boss)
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
		var extra: float = 30.0 if (m as Monster).is_boss else 0.0
		if dx >= (-20.0 if include_close else -8.0) - extra and dx <= reach + extra and absf(m.position.y - p.position.y) <= depth_tolerance * 1.5 + extra * 0.5:
			out.append(m)
	return out


## 바닥 위 타원 범위 (깊이 방향은 납작하게)
# ---------------------------------------------------------------- 파괴 오브젝트 (상자·화약통)

func _setup_breakables() -> void:
	breakables.clear()
	var cfg: Dictionary = _tuning["breakables"]
	if not plan["type"] in Array(cfg["floor_types"]):
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = floor_num * 7919   # 같은 층은 늘 같은 자리
	var kinds: Array = []
	for k: String in cfg["weights"]:
		for i: int in int(cfg["weights"][k]):
			kinds.append(k)
	for z: int in _zones.size():
		if _zones[z]["boss"]:
			continue
		var n: int = rng.randi_range(int(cfg["per_zone"][0]), int(cfg["per_zone"][1]))
		for i: int in n:
			var b: Breakable = Breakable.new()
			var x: float = _zone_left(z) + rng.randf_range(float(cfg["x_range"][0]), float(cfg["x_range"][1]))
			var y: float = lerpf(band.x, band.y, rng.randf_range(float(cfg["depth"][0]), float(cfg["depth"][1])))
			b.setup(self, kinds[rng.randi() % kinds.size()], Vector2(x, y))
			_actors.add_child(b)
			b.smashed.connect(_on_smashed)
			breakables.append(b)
	_setup_cages()
	_setup_floor_objects()


## 34층 포로 해방: 전투 구역마다 감옥 우리 (tuning floors.events kind cages)
func _setup_cages() -> void:
	cages_freed = 0
	var ev: Dictionary = _tuning["floors"].get("events", {}).get(str(floor_num), {})
	if String(ev.get("kind", "")) != "cages":
		return
	for z: int in _zones.size():
		if _zones[z]["boss"]:
			continue
		for i: int in int(ev.get("per_zone", 1)):
			var b: Breakable = Breakable.new()
			var x: float = _zone_left(z) + float(ev.get("x", 420)) + 60.0 * i
			b.setup(self, "cage", Vector2(x, lerpf(band.x, band.y, float(ev.get("depth", 0.3)))))
			_actors.add_child(b)
			b.smashed.connect(_on_smashed)
			breakables.append(b)


func cage_count() -> int:
	var n: int = 0
	for b: Breakable in breakables:
		if b.kind == "cage":
			n += 1
	return n


func _on_smashed(b: Breakable, attacker: Node2D) -> void:
	var c: Dictionary = b.cfg
	var burst: Color = Color.html(String(c.get("burst_color", "#cc9a4d")))
	spawn_fx({"kind": "burst", "pos": b.position, "radius": 22.0, "color": burst, "life": 0.3})
	if c.has("open_texture") and ResourceLoader.exists(String(c["open_texture"])):   # 열린 상자가 잠깐 보였다 사라짐
		spawn_fx({"kind": "sprite", "pos": b.position, "texture": texture(String(c["open_texture"])), "life": float(_feel.get("chest_open_time", 0.9))})
	if bool(c.get("sparkle", false)):
		spawn_fx({"kind": "ring", "pos": b.position, "radius": 40.0, "color": burst, "life": 0.4})
		add_shake(2.5)
	var who: Player = attacker as Player
	if b.kind == "cage":
		var ev: Dictionary = _tuning["floors"]["events"][str(floor_num)]
		cages_freed += 1
		for p: Player in allies():
			p.heal(maxi(1, roundi(float(p.max_hp) * float(ev.get("heal_ratio", 0.0)))))
		_hud.show_hint(tr("CAGE_FREED") % [cages_freed, cage_count()])
		AudioBus.sfx("potion")
		print("[FloorStage] 포로 해방 %d/%d" % [cages_freed, cage_count()])
		return
	if b.kind in ["cart", "snow_mound", "nest"]:   # 층 오브젝트: 부수면 금화 + 안내 (수레 불·숨은 몬스터·둥지가 멈춤)
		var cg: int = int(c["gold_base"]) + int(c["gold_per_floor"]) * floor_num
		if GameState.has_profile():
			GameState.profile["gold"] = int(GameState.profile["gold"]) + cg
		show_number(b, cg, "gold")
		_hud.show_hint(tr(String(c.get("broken_text", "CART_BROKEN"))))
		AudioBus.sfx("explosion" if b.kind == "cart" else "gold")
		print("[FloorStage] %s 부숨 → 금화 %d" % [b.kind, cg])
		return
	if b.kind == "barrel":
		var r: float = float(c["radius"])
		spawn_fx({"kind": "ring", "pos": b.position, "radius": r, "color": Color(1, 0.5, 0.15), "life": 0.4})
		add_shake(4.0)
		AudioBus.sfx("explosion")
		if who != null:
			for m: Node2D in enemies_in_circle(b.position, r):
				deal_hit(who, m, {"coef": float(c["coef"]), "element": String(c.get("element", "fire")), "knockdown": true,
						"knockback": 120.0 * signf(m.position.x - b.position.x), "stagger": 60.0, "shake": 3.0})
		return
	# 상자: 금화·회복·포션 중 하나 (+ 등급별로 늘 주는 것)
	var drops: Array = Array(c.get("guaranteed", []))
	if not (c.get("drops", {}) as Dictionary).is_empty():
		var roll: float = randf()
		var pick: String = "gold"
		for k: String in c["drops"]:
			roll -= float(c["drops"][k])
			if roll <= 0.0:
				pick = k
				break
		if not drops.has(pick):
			drops.append(pick)
	for drop: String in drops:
		_crate_drop(b, c, String(drop), who)
	if b.kind in ["crate", "crate_iron", "crate_gold"]:
		_item_drop(b.kind, b)
	print("[FloorStage] 상자 부숨 (%s) → %s" % [b.kind, ", ".join(drops)])


func _crate_drop(b: Breakable, c: Dictionary, drop: String, who: Player) -> void:
	match drop:
		"gold":
			var g: int = roundi(float(int(c["gold_base"]) + int(c["gold_per_floor"]) * floor_num) * float(c.get("gold_mult", 1.0)))
			if GameState.has_profile():
				GameState.profile["gold"] = int(GameState.profile["gold"]) + g
			show_number(b, g, "gold")
			AudioBus.sfx("gold")
		"heal":
			for p: Player in allies():
				if p.position.distance_to(b.position) <= float(c["heal_radius"]) or p == who:
					p.heal(maxi(1, roundi(float(p.max_hp) * float(c["heal_ratio"]))))
			_hud.show_hint(tr("BREAK_HEAL"))
			AudioBus.sfx("potion")
		"potion":
			potions_left += 1
			_hud.set_potions(potions_left)
			_hud.show_hint(tr("BREAK_POTION"))
			AudioBus.sfx("level_up")


# ---------------------------------------------------------------- 모닥불 (빙결 해제)

func _setup_campfires() -> void:
	_campfires.clear()
	var cfg: Dictionary = _tuning["floors"].get("campfire", {})
	for e: Variant in _tuning["floors"].get("campfires", {}).get(str(floor_num), []):
		var zone: int = int(e["zone"])
		if zone >= _zones.size():
			continue
		var c: Campfire = Campfire.new()
		c.radius = float(cfg.get("radius", 40.0))
		if ResourceLoader.exists(String(cfg.get("texture", ""))):
			c.tex = texture(String(cfg["texture"]))
		c.position = Vector2(_zone_left(zone) + float(e["x"]), lerpf(band.x, band.y, float(e.get("depth", 0.4))))
		_actors.add_child(c)
		_campfires.append(c)
	if not _campfires.is_empty():
		print("[FloorStage] 모닥불 %d개" % _campfires.size())


## 곁에 선 아군의 빙결·얼어붙음을 풀어 줌
func _update_campfires(delta: float) -> void:
	if _campfires.is_empty():
		return
	_campfire_timer -= delta
	if _campfire_timer > 0.0:
		return
	_campfire_timer = float(_tuning["floors"].get("campfire", {}).get("tick", 0.25))
	for c: Campfire in _campfires:
		for a: Player in allies():
			if not in_ellipse(a.position, c.position, c.radius):
				continue
			if a.status.has("freeze") or a.status.has("frozen"):
				a.status.clear("freeze")
				a.status.clear("frozen")
				spawn_fx({"kind": "ring", "pos": a.position, "radius": 18.0, "color": Color(1, 0.6, 0.25), "life": 0.35})
				if a == leader and not _campfire_hinted:
					_campfire_hinted = true
					_hud.show_hint(tr("CAMPFIRE_WARM"))


# ---------------------------------------------------------------- 층 전용 오브젝트 (섹터 1: 수레·흔적·독 웅덩이·함정, 섹터 2: 눈더미·독침 둥지·창고 상자)

## 전투 구역마다 n개 자리 (층마다 같은 자리, 파괴 오브젝트와 같은 범위)
func _object_spots(n: int, salt: int) -> Array[Vector2]:
	var cfg: Dictionary = _tuning["breakables"]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = floor_num * 104729 + salt
	var out: Array[Vector2] = []
	for z: int in _zones.size():
		if _zones[z]["boss"]:
			continue
		for i: int in n:
			out.append(Vector2(_zone_left(z) + rng.randf_range(float(cfg["x_range"][0]), float(cfg["x_range"][1])),
					lerpf(band.x, band.y, rng.randf_range(float(cfg["depth"][0]), float(cfg["depth"][1])))))
	return out


func _setup_floor_objects() -> void:
	floor_objects.clear()
	var list: Array = _tuning["floors"].get("objects", {}).get(str(floor_num), [])
	for i: int in list.size():
		var e: Dictionary = list[i]
		var kind: String = String(e["kind"])
		var spots: Array[Vector2] = []
		if e.has("per_zone"):
			spots = _object_spots(int(e["per_zone"]), i)
		else:
			var z: int = mini(int(e.get("zone", 0)), _zones.size() - 1)
			spots = [Vector2(_zone_left(z) + float(e.get("x", 300)), lerpf(band.x, band.y, float(e.get("depth", 0.5))))]
		for pos: Vector2 in spots:
			if _tuning["breakables"]["types"].has(kind):   # 칠 수 있는 것 (수레·눈더미·둥지·창고 상자)
				var b: Breakable = Breakable.new()
				b.setup(self, kind, pos)
				b.extra = e
				_actors.add_child(b)
				b.smashed.connect(_on_smashed)
				breakables.append(b)
				continue
			var o: FloorObject = FloorObject.new()
			o.setup(kind, e, pos)
			var tex_path: String = String(_tuning["floors"].get("object_textures", {}).get(kind, ""))
			if tex_path != "" and ResourceLoader.exists(tex_path):
				o.tex = texture(tex_path)
			if kind == "trace":
				_actors.add_child(o)   # 흔적은 캐릭터와 같이 깊이 정렬
			else:
				add_child(o)   # 웅덩이·함정은 바닥: 배경 위, 캐릭터 층(_actors) 바로 아래
				move_child(o, _actors.get_index())
			floor_objects.append(o)
		if kind == "trace" and GameState.has_flag(String(e.get("flag", ""))):
			for o: FloorObject in floor_objects:
				if o.kind == "trace":
					o.armed = false   # 이미 읽은 흔적
		if bool(e.get("hint", true)):
			_hud.show_hint(tr("OBJ_HINT_" + kind.to_upper()))
	# 12층 함정 해체 (씨프 보너스): 파티에 씨프(하위 캐릭터 포함)가 있으면 층 시작 때 모두 해체
	var traps: Array[FloorObject] = []
	for o: FloorObject in floor_objects:
		if o.kind == "trap":
			traps.append(o)
	if not traps.is_empty():
		var thief: bool = false
		for p: Player in party:
			thief = thief or p.class_id == "thief"
		for o: FloorObject in traps:
			o.cfg["_visible"] = thief
			if thief:
				o.armed = false
		if thief:
			var gold: int = traps.size() * int(traps[0].cfg.get("thief_gold", 0))
			if GameState.has_profile():
				GameState.profile["gold"] = int(GameState.profile["gold"]) + gold
			_hud.show_hint(tr("TRAP_THIEF") % [traps.size(), gold])
			print("[FloorStage] 씨프가 함정 %d개 해체 → 금화 %d" % [traps.size(), gold])


func _update_floor_objects(delta: float) -> void:
	if floor_objects.is_empty() and breakables.is_empty():
		return
	_object_timer -= delta
	_pool_timer -= delta
	_cart_timer -= delta
	var pool_tick: bool = _pool_timer <= 0.0
	if pool_tick:
		_pool_timer = 1.0
	if _cart_timer <= 0.0:
		_cart_timer = float(_tuning["breakables"]["types"]["cart"].get("tick", 1.0))
		for b: Breakable in breakables:
			if b.kind != "cart" or b.is_dead:
				continue
			var r: float = float(b.cfg["radius"])
			for p: Player in allies():
				if in_ellipse(p.position, b.position, r) and p.z < 4.0:
					p.try_apply_status("burn", 1)
			for m: Node2D in enemies_in_circle(b.position, r):
				(m as Monster).status.apply("burn", 1)
	if pool_tick:   # 독 웅덩이는 1초마다 (함정·흔적의 0.1초 확인과 따로)
		for o: FloorObject in floor_objects:
			if o.kind != "poison_pool":
				continue
			for p: Player in allies():
				if p.z < 4.0 and in_ellipse(p.position, o.position, o.radius) and p.status.stacks("poison") < int(o.cfg.get("stack_cap", 2)):
					p.try_apply_status("poison", 1)
	if _object_timer > 0.0:
		return
	_object_timer = 0.1
	_update_lurkers()
	for o: FloorObject in floor_objects:
		match o.kind:
			"trap":
				if not o.armed:
					continue
				for p: Player in allies():
					if p.z < 4.0 and not p.is_invulnerable() and in_ellipse(p.position, o.position, o.radius):
						o.armed = false
						spawn_fx({"kind": "burst", "pos": o.position, "radius": 16.0, "color": Color(0.85, 0.85, 0.9), "life": 0.25})
						AudioBus.sfx("hit_heavy")
						_environment_hit(p, float(o.cfg.get("damage", 0.1)), o.position.x, false, [], "physical")
						print("[FloorStage] 함정 밟음: %s" % p.class_id)
						break
			"trace":
				if o.armed and leader != null and leader.position.distance_to(o.position) <= o.radius:
					o.armed = false
					GameState.set_flag(String(o.cfg.get("flag", "trace")), "found")
					_hud.show_banner(tr("TRACE_F%d" % floor_num), 5.0)
					AudioBus.sfx("ui_select")


## 28층 눈더미·36층 독침 둥지 (섹터 2 층 오브젝트): 전투 중이고 화면 안에 있을 때만
##  - snow_mound: 아군이 trigger_radius 안에 오면 ambush_id 몬스터 ambush_count마리가 튀어나오고 눈더미는 사라짐
##  - nest: first_delay초 뒤부터 every[최소, 최대]초마다 spawn_id 몬스터 1마리 (max_spawns까지)
func _update_lurkers() -> void:
	if phase != Phase.FIGHT and phase != Phase.WAVE_BREAK:
		return
	var xr: Vector2 = screen_x_range()
	for b: Breakable in breakables:
		if b.is_dead or b.position.x < xr.x or b.position.x > xr.y:
			continue
		match b.kind:
			"snow_mound":
				for p: Player in allies():
					if in_ellipse(p.position, b.position, float(b.extra.get("trigger_radius", 30))):
						_snow_ambush(b)
						break
			"nest":
				if b.spawned >= int(b.extra.get("max_spawns", 3)):
					continue
				if b.next_at < 0.0:
					b.next_at = _game_time + float(b.extra.get("first_delay", 3.0))
				elif _game_time >= b.next_at:
					var ev: Array = b.extra.get("every", [6.0, 8.0])
					b.next_at = _game_time + randf_range(float(ev[0]), float(ev[1]))
					var m: Monster = _monster_pool.acquire() as Monster
					if m == null:
						continue   # 동시 상한이면 다음 차례에
					b.spawned += 1
					m.spawn(String(b.extra.get("spawn_id", "36")), b.position + Vector2(randf_range(-10, 10), 4), floor_num)
					spawn_fx({"kind": "burst", "pos": b.position, "radius": 16.0, "color": Color(0.55, 0.8, 0.3), "life": 0.3})
					print("[FloorStage] 둥지에서 #%s 기어 나옴 (%d/%d)" % [String(b.extra.get("spawn_id", "36")), b.spawned, int(b.extra.get("max_spawns", 3))])


func _snow_ambush(b: Breakable) -> void:
	b.burst()
	spawn_fx({"kind": "burst", "pos": b.position, "radius": 24.0, "color": Color(0.92, 0.95, 1.0), "life": 0.35})
	add_shake(2.0)
	AudioBus.sfx("hit_heavy")
	var n: int = 0
	for i: int in int(b.extra.get("ambush_count", 1)):
		var m: Monster = _monster_pool.acquire() as Monster
		if m == null:
			break
		m.spawn(String(b.extra.get("ambush_id", "28")), b.position + Vector2((i * 2 - 1) * 12.0, randf_range(-4, 4)), floor_num)
		n += 1
	if not _ambush_hinted:
		_ambush_hinted = true
		_hud.show_hint(tr("SNOW_AMBUSH"))
	print("[FloorStage] 눈더미 기습: %d마리" % n)


## AI용: 가장 가까운 모닥불 (max_dist 안, 없으면 null)
func nearest_campfire(pos: Vector2, max_dist: float) -> Campfire:
	var best: Campfire = null
	var best_d: float = max_dist
	for c: Campfire in _campfires:
		var d: float = c.position.distance_to(pos)
		if d <= best_d:
			best_d = d
			best = c
	return best


## AI용: 화면 안에서 가장 가까운, 아직 안 부서진 파괴 오브젝트 (kinds 종류만)
## kinds 앞쪽 종류가 먼저 (감옥 우리 같은 목표가 상자보다 먼저), 같은 종류면 가까운 것
func nearest_breakable(pos: Vector2, max_dist: float, kinds: Array) -> Breakable:
	var xr: Vector2 = screen_x_range()
	var best: Breakable = null
	var best_rank: int = kinds.size()
	var best_d: float = max_dist
	for b: Breakable in breakables:
		if b.is_dead or not b.kind in kinds or b.position.x < xr.x or b.position.x > xr.y:
			continue
		var d: float = b.position.distance_to(pos)
		var rank: int = kinds.find(b.kind)
		if d <= max_dist and (rank < best_rank or (rank == best_rank and d <= best_d)):
			best_rank = rank
			best_d = d
			best = b
	return best


func in_ellipse(point: Vector2, center: Vector2, radius: float) -> bool:
	var dx: float = (point.x - center.x) / radius
	var dy: float = (point.y - center.y) / maxf(radius * 0.45, depth_tolerance)
	return dx * dx + dy * dy <= 1.0


func enemies_in_circle(center: Vector2, radius: float) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for m: Node2D in enemies():
		if in_ellipse(m.position, center, radius + (40.0 if (m as Monster).is_boss else 0.0)):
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


## 싸움 중 아군이 갈 수 있는 오른쪽 끝 x (battle_line.fight_right_ratio, 2026-12-14). 걷는 중(GO)은 끝 없음
func party_right_cap() -> float:
	var ratio: float = float(_tuning.get("battle_line", {}).get("fight_right_ratio", 1.0))
	if _camera == null or phase not in [Phase.FIGHT, Phase.WAVE_BREAK] or ratio >= 1.0:
		return INF
	return _camera.position.x - VIEW_W / 2.0 + VIEW_W * ratio


## 화면에 들어온 몬스터가 더 오른쪽으로 가지 않는 x (아군 끝 + enemy_right_extra, 근접이 닿게)
func enemy_right_cap() -> float:
	return party_right_cap() + float(_tuning.get("battle_line", {}).get("enemy_right_extra", 30))


## 지금 화면 안에서 몬스터가 설 수 있는 x 범위
func screen_x_range() -> Vector2:
	var left: float = (_camera.position.x if _camera != null else _zone_left(_zone) + VIEW_W / 2.0) - VIEW_W / 2.0
	return Vector2(left + 16.0, left + VIEW_W - 16.0)


# ---------------------------------------------------------------- 피해 (아군 → 적)

## 언데드 몬스터인지 (tuning advance.undead_ids, 천벌의 십자 즉사)
func is_undead(monster_id: String) -> bool:
	return monster_id in (_tuning.get("advance", {}).get("undead_ids", []) as Array)


## 공격 한 번을 계산하고 적용. p = {coef, element, status[id,n], knockback, knockdown, launch, stagger, crit, bonus_vs, bonus, hitstop, shake, skill}
func deal_hit(attacker: Node2D, target: Node2D, p: Dictionary) -> int:
	if target is Breakable:
		(target as Breakable).take_hit(attacker)   # 파괴 오브젝트: 피해 대신 한 대씩
		return 0
	var m: Monster = target as Monster
	if m == null or m.is_dead or m.state == Monster.State.INACTIVE or attacker == null:
		return 0
	var atk_member: Player = attacker as Player
	var element: String = p.get("element", "physical")
	var emult: float = Combat.element_mult(element, m.weakness)
	if p.has("bonus_vs") and String(p["bonus_vs"]) in m.element.split("|"):
		emult *= float(p.get("bonus", 1.5))
	emult *= m.status.consume_freeze_bonus()
	emult *= atk_member.passive_damage_mult(m, element)   # 패시브 (기획서 1-6)
	emult *= atk_member.team_damage_mult(element)   # 직업 조합 시너지·스테이지 유리한 직업 (2026-12-06)
	emult *= atk_member.option_damage_mult(m, element, String(p.get("skill", "")))   # 장비 추가 옵션 (2-1)
	emult *= m.mark_mult()   # 팔라딘 심판의 낙인 (2026-12-06)
	emult *= m.status.taken_mult()   # 섀도우 캐스터 침식 (전직기획 4-6)
	emult *= atk_member.consume_next_hit()   # 어쌔신 그림자 은신: 다음 타격
	var crit: bool = bool(p.get("crit", false)) or atk_member.consume_dodge_crit() or Combat.roll_crit(atk_member.crit_rate_vs(m))
	var attack: float = Combat.attack_for_element(atk_member.stats, element)
	var crit_mult: float = Combat.CRIT_MULT + float(p.get("crit_bonus", 0.0)) if crit else 1.0   # 암살: 치명 피해 +30%
	var dmg: int = Combat.calc_damage(attack, float(p.get("coef", 1.0)), m.defense * m.status.defense_mult(), emult, crit_mult)
	var hit: Dictionary = {
		"damage": dmg, "crit": crit, "element": element, "from_x": attacker.position.x, "attacker": attacker, "skill": p.get("skill", ""),
		"knockback": float(p.get("knockback", 0.0)), "knockdown": p.get("knockdown", false),
		"launch": p.get("launch", false), "stagger": float(p.get("stagger", 20)),
	}
	if m.is_boss:   # 직업 고유 역할 (2026-12-06, tuning class_roles): 파이터 그로기, 드워프 부위 파괴
		var role: Dictionary = _tuning.get("class_roles", {}).get(atk_member.class_id, {})
		hit["stagger"] = float(hit["stagger"]) * float(role.get("boss_stagger_mult", 1.0))
		hit["part_mult"] = float(role.get("part_mult", 1.0))
		if atk_member.adv("part_break_mult") > 0.0:   # 룬 브레이커: 부위 파괴 ×2.0 (기본 ×1.5 대신)
			hit["part_mult"] = atk_member.adv("part_break_mult")
		hit["part_mult"] = float(hit["part_mult"]) * float(p.get("part_mult", 1.0))   # 천벌의 십자·대지 분쇄
		hit["ignore_shield"] = bool(p.get("shield_break", false))   # 포격: 그 타격만 드래곤 속성 보호막 무시 (확정, 12-08)
		if p.has("part_break"):   # 대지 분쇄: 부위 1곳 즉시 파괴 (드래곤은 부위 HP 일부)
			hit["part_break"] = p["part_break"]
	elif bool(p.get("execute_undead", false)) and not m.is_elite and is_undead(m.monster_id):   # 천벌의 십자: 일반 언데드 즉사
		hit["damage"] = m.max_hp * 100   # 물리 감소·가드가 깎아도 쓰러지게
	m.receive_hit(hit)
	dmg = int(hit["damage"])   # 몬스터 특성(물리 감소·가드)으로 바뀐 값
	if atk_member.controlled or crit:
		AudioBus.sfx("crit" if crit else ("hit_heavy" if p.get("knockdown", false) or float(p.get("coef", 1.0)) >= 1.5 else "hit_light"))
	if m is Boss and (m as Boss).shield_active:
		AudioBus.sfx("shield")
	var st: Array = p.get("status", [])
	if m.is_boss and p.has("boss_status"):   # 보스에게는 다른 상태이상
		st = p["boss_status"]
	if m.is_boss and p.has("boss_slow"):   # 시간 정지장: 보스는 정지 대신 이동·공격 속도 둔화 [배율, 초]
		st = []
		if not m.is_dead:
			m.apply_slow(float(p["boss_slow"][0]), float(p["boss_slow"][1]))
			spawn_fx({"kind": "ring", "pos": m.position + Vector2(0, -40), "radius": 60.0, "color": Color(0.75, 0.82, 1.0, 0.9), "life": 0.6})
	var dur_mult: float = atk_member.debuff_time_mult()   # 섀도우 캐스터 디버프 시간 +20%
	if st.size() >= 2 and not m.is_dead:
		m.status.apply(st[0], int(st[1]), dur_mult)
	for es: Variant in p.get("extra_status", []):   # 공포의 장막·심연의 문
		if not m.is_dead and (es as Array).size() >= 2:
			m.status.apply(es[0], int(es[1]), dur_mult)
	if String(p.get("skill", "")) == "" and not m.is_dead:   # 기본 공격: 검의 극의 검기, 바람 정령 빙의 번개
		atk_member.on_basic_hit(m)
		for bid: String in atk_member.buffs:
			var eh: Dictionary = atk_member.buffs[bid]["cfg"].get("extra_hit", {})
			if not eh.is_empty():
				deal_hit(atk_member, m, {"coef": float(eh["coef"]), "element": String(eh.get("element", "physical")), "skill": bid,
						"stagger": 0, "hitstop": 0.0, "shake": 0.0})
	for oh: Dictionary in atk_member.set_on_hit:   # 신화 3세트 (기획서 6-2): 확률, 쌓는 상한, 캐릭터별 간격
		var sid: String = String(oh["status"])
		if m.is_dead or atk_member.clock < float(atk_member.set_proc_next.get(sid, 0.0)):
			continue
		if m.status.stacks(sid) >= int(oh.get("stack_cap", 99)) or randf() >= float(oh["chance"]):
			continue
		m.status.apply(sid, int(oh["stacks"]))
		atk_member.set_proc_next[sid] = atk_member.clock + float(oh.get("cooldown", 0.0))
	if p.get("skill", "") == "" or atk_member.skills.get("ultimate", {}).get("id", "") != p.get("skill", ""):
		atk_member.gain_ult(float(_tuning["player"]["ult_gain_hit"]))
	atk_member.damage_dealt += dmg
	# 피해 숫자는 리더 것만 (동료 숫자까지 뜨면 내 피해를 알아보기 어려움). 스킬 타격은 누구든 타격 효과가 터짐
	var is_skill: bool = String(p.get("skill", "")) != ""
	if atk_member == leader:
		var kind: String = "crit" if crit else ("weak" if emult > 1.01 else ("skill" if is_skill else "normal"))
		var colored: bool = kind == "skill" and not element in ["physical", "none", ""]   # 물리 스킬은 하늘색(STYLES)
		show_number(m, dmg, kind, element_color(element) if colored else Color(0, 0, 0, 0))
	if is_skill:
		_impact(m, element_color(element), 1 if atk_member == leader else 0, crit)
	elif atk_member == leader:
		_impact(m, Color(1, 1, 1), 2, crit)
	# 손맛: 리더의 타격만 멈춤을 크게, 동료 타격은 살짝 흔들기만
	if atk_member.controlled:
		_hitstop(float(p.get("hitstop", 0.05)) * (1.4 if crit else 1.0))
		_shake = maxf(_shake, float(p.get("shake", 1.0)) * (1.5 if crit else 1.0))
	else:
		_shake = maxf(_shake, float(p.get("shake", 1.0)) * 0.3)
	return dmg


# ---------------------------------------------------------------- 피해 (적 → 아군)

## opts = {knockback, knockdown, stagger, status[id,n], no_flinch}
func enemy_attack(source: Node2D, target: Node2D, coef: float, opts: Dictionary) -> void:
	var p: Player = target as Player
	var m: Monster = source as Monster
	if p == null or p.is_dead or m == null:
		return
	if randf() < m.status.miss_chance():
		show_number(p, 0, "miss")
		return
	var taken: float = incoming_damage_mult * (p.element_taken_mult if m.element != "physical" else 1.0)   # 시너지: 속성 피해 감소
	var dmg: int = roundi(float(Combat.calc_damage(m.attack_value(), coef, p.effective_defense())) * taken * m.status.dealt_mult())   # 쇠약
	var hit: Dictionary = {"damage": dmg, "element": m.element, "from_x": source.position.x, "attacker": source,
			"knockback": float(opts.get("knockback", 0.0)), "knockdown": opts.get("knockdown", false),
			"stagger": 0.0 if opts.get("no_flinch", false) else float(opts.get("stagger", 20.0))}
	var hp_before: int = p.hp
	p.receive_hit(hit)
	var st: Array = opts.get("status", [])
	if st.size() >= 2 and p.hp < hp_before and not p.is_dead:
		p.try_apply_status(st[0], int(st[1]))
	if p == leader and p.hp < hp_before:
		_hitstop(0.04)
		_shake = maxf(_shake, 2.0)
		GameInput.rumble("heavy" if opts.get("knockdown", false) else "hurt")   # 컨트롤러 진동
		AudioBus.sfx("player_hurt")


func on_player_hit(target: BeltActor) -> void:
	if target == leader:
		_hitstop(0.04)
		_shake = maxf(_shake, 2.0)


func on_skill_cast(member: Player, row: Dictionary) -> void:
	var is_ult: bool = member.skills.get("ultimate", {}).get("id", "") == row["id"]
	var ec: Color = element_color(String(row.get("element", "physical")))
	# 필살기: 누가 쓰든 화면을 가로지르는 이름 띠 + 잠깐 느리게 (2026-11-30 '스킬 쓰는 게 보이게')
	if is_ult:
		_hud.ult_cutin(member, tr("SKILL_" + String(row["id"]).to_upper()), ec)
		_hitstop(float(_feel.get("ult_cutin_slow", 0.18)))
		add_shake(float(_feel.get("ult_shake", 4.0)))
	# 동료 스킬: 머리 위에 스킬 이름 (리더는 화면 가운데 큰 글씨)
	if member != leader and not is_ult:
		spawn_fx({"kind": "label", "pos": member.position, "follow": member, "text": tr("SKILL_" + String(row["id"]).to_upper()),
				"color": ec.lightened(0.3), "life": float(_feel.get("ally_skill_label_time", 1.1))})
		spawn_fx({"kind": "ring", "pos": member.position, "radius": float(_feel.get("cast_ring_radius", 44)) * 0.6, "color": ec, "life": 0.25})
	if member == leader:
		_hud.popup_skill(tr("SKILL_" + String(row["id"]).to_upper()), element_color(String(row.get("element", "physical"))))
		AudioBus.sfx("ultimate" if is_ult else "skill")
		# 스킬을 썼다는 표시: 리더 발밑에서 속성 색 고리가 퍼짐
		var c: Color = element_color(String(row.get("element", "physical")))
		add_shake(float(_feel.get("cast_shake", 2.0)))
		spawn_fx({"kind": "ring", "pos": member.position, "radius": float(_feel.get("cast_ring_radius", 44)), "color": c, "life": 0.3})
		spawn_fx({"kind": "ring", "pos": member.position, "radius": float(_feel.get("cast_ring_radius", 44)) * 0.6, "color": Color(1, 1, 1), "life": 0.2})


func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _hitstop(seconds: float) -> void:
	if seconds <= 0.0:
		return
	# 완전히 멈추면 툭툭 끊겨 보여서, 아주 느리게(tuning feel.hitstop_scale) + 길이 배율(hitstop_mult)
	Engine.time_scale = _base_time_scale * float(_feel.get("hitstop_scale", 0.05))
	_hitstop_left = maxf(_hitstop_left, seconds * float(_feel.get("hitstop_mult", 1.0)))


# ---------------------------------------------------------------- 풀에서 꺼내 쓰는 것들

## 속성 색 (tuning feel.element_colors)
func element_color(element: String) -> Color:
	var cols: Dictionary = _feel.get("element_colors", {})
	return Color.html(String(cols.get(element.split("|")[0], cols.get("physical", "#ffffff"))))


## 맞은 자리에 타격 효과. size: 0 동료 스킬, 1 리더 스킬, 2 리더 기본 공격 (tuning feel.impact_radius)
func _impact(target: Node2D, color: Color, size: int, crit: bool) -> void:
	var r: float = float(_feel.get("impact_radius", [14, 26, 12])[size])
	if crit:
		r *= 1.3
	var z_off: float = (target as BeltActor).z if target is BeltActor else 0.0
	var h: float = 60.0 if target is Boss else 26.0
	spawn_fx({"kind": "impact", "pos": target.position + Vector2(randf_range(-4, 4), -h - z_off + randf_range(-4, 4)),
			"radius": r, "color": color, "life": float(_feel.get("impact_life", 0.22)), "solid": size == 1})


## kind: normal, crit, weak, skill, player, heal, dot, miss, gold
## 아군 쪽 숫자(받은 피해·회복·회피)도 리더 것만
func show_number(target: Node2D, amount: int, kind: String, tint: Color = Color(0, 0, 0, 0)) -> void:
	if target is Player and target != leader:
		return
	# 리더가 최대 HP의 일정 비율 이상을 한 번에 맞으면 화면 가장자리가 빨갛게 (UI 3단계, 피해 숫자 설정과 상관없이)
	if kind == "player" and target == leader and amount >= leader.max_hp * float(_feel.get("edge_flash_ratio", 0.15)):
		_hud.edge_flash(Color(0.9, 0.08, 0.08), clampf(float(amount) / float(leader.max_hp) * 2.0, 0.4, 1.0),
				float(_feel.get("edge_flash_time", 0.45)))
	# 설정 '피해 숫자 표시': 끄기 / 줄이기(치명·약점·회복·빗나감과 리더가 받은 피해만)
	match String(GameSettings.get_value("damage_numbers")):
		"off":
			return
		"reduced":
			if target != leader and not Array(_tuning["settings"]["reduced_number_kinds"]).has(kind):
				return
	# 짧은 사이에 같은 대상에 피해 숫자가 또 뜨면: 피해는 숫자 하나에 더해서 다시 튀어나오게 (연타가 겹쳐 못 읽던 것),
	# 나머지(지속 피해·금화 등)는 한 칸씩 위로
	var now: float = _clock
	var key: int = target.get_instance_id()
	var st: Array = _number_stack.get(key, [-99.0, 0, null])
	var recent: bool = now - float(st[0]) < float(_feel.get("number_stack_time", 0.35))
	var prev: DamageNumber = st[2] as DamageNumber if st.size() > 2 and is_instance_valid(st[2]) else null
	if recent and prev != null and prev.visible and prev.owner_key == key and DamageNumber.MERGE.has(kind) and prev.can_merge():
		prev.merge(amount, kind, tint)
		_number_stack[key] = [now, int(st[1]), prev]
		return
	var n: DamageNumber = _number_pool.acquire(true) as DamageNumber
	var z_off: float = (target as BeltActor).z if target is BeltActor else 0.0
	var top: float = 62.0
	if target is Boss:
		top = 110.0
	var step: int = int(st[1]) + 1 if recent else 0
	n.owner_key = key
	_number_stack[key] = [now, step, n]
	var pos: Vector2 = target.position + Vector2(randf_range(-8, 8), -top - z_off - float(step % 4) * float(_feel.get("number_stack_gap", 14)))
	n.show_number(pos, amount, kind, float(_feel["damage_number_time"]), float(_feel["damage_number_rise"]), tint)


func spawn_projectile(params: Dictionary) -> void:
	var p: Projectile = _projectile_pool.acquire(true) as Projectile
	p.setup(params)


## 보스 스킬 이름 (2026-12-06): 보스 HP 막대 아래 리본
func boss_skill_popup(text: String, color: Color, seconds: float, rage: bool) -> void:
	if _hud != null:
		_hud.boss_skill(text, color, seconds, rage)


## 드래곤 분노 모드 알림: 가운데 큰 글 + 화면 가장자리 붉은 번쩍임
func boss_rage_alert(b: Boss, color: Color) -> void:
	if _hud == null:
		return
	_hud.show_banner(tr("BOSS_RAGE") + "
" + tr("BOSS_RAGE_SUB") % tr("BOSS_" + b.boss_id.to_upper()), 2.5)
	_hud.edge_flash(color, 0.8, 1.2)
	_hud.set_boss_rage(true)


func spawn_fx(params: Dictionary) -> void:
	var fx: SkillFx = _fx_pool.acquire(true) as SkillFx
	fx.setup(params)


## 이 자리를 덮은 적 장판 (없으면 null). AI 동료가 장판 밖으로 나갈 때 씀
func enemy_hazard_at(pos: Vector2) -> Hazard:
	for n: Node in _hazard_pool.active_nodes():
		var h: Hazard = n as Hazard
		if h != null and h.owner_monster != null and not h.is_finished() and in_ellipse(pos, h.position, h.radius):
			return h
	return null


func spawn_hazard(owner: Node2D, pos: Vector2, params: Dictionary) -> void:
	var h: Hazard = _hazard_pool.acquire(true) as Hazard
	h.setup(owner, Vector2(pos.x, clampf(pos.y, band.x, band.y)), params, float(_tuning["hazard"]["tick"]))


func _recycle() -> void:
	for pool: ObjectPool in [_number_pool, _projectile_pool, _fx_pool, _hazard_pool]:
		for n: Node in pool.active_nodes():
			if n.call("is_finished"):
				pool.release(n)


## 테스트·성능 확인용: 지금 쓰는 개수
func active_counts() -> Dictionary:
	return {"monsters": _monster_pool.active_count(), "projectiles": _projectile_pool.active_count(),
			"fx": _fx_pool.active_count(), "numbers": _number_pool.active_count(), "hazards": _hazard_pool.active_count()}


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
	if phase in [Phase.FIGHT, Phase.WAVE_BREAK]:   # 12-14 싸움 중엔 오른쪽 1/5에 안 들어감 (battle_line.fight_right_ratio)
		bounds.end.x = minf(bounds.end.x, party_right_cap())
	for p: Player in party:
		p.move_bounds = bounds
	if boss != null and boss.state != Monster.State.INACTIVE:
		boss.position.x = clampf(boss.position.x, cam_x - VIEW_W / 2.0 + 40.0, cam_x + VIEW_W / 2.0 - 40.0)
	# 카메라 위치 = 싸움 화면 가운데. 아래 띠에 바닥이 가리지 않게 FIELD_SHIFT_Y만큼 아래를 비춤 (그림이 위로)
	var base: Vector2 = Vector2(0.0, Hud.FIELD_SHIFT_Y)
	if _shake > 0.0:
		var amp: float = _shake if GameSettings.get_bool("screen_shake") else 0.0   # 접근성: 화면 흔들림 끄기
		_camera.offset = base + Vector2(randf_range(-amp, amp), randf_range(-amp, amp)).round()
		_shake = maxf(0.0, _shake - float(_feel["shake_decay"]) * delta)
	else:
		_camera.offset = base


# ---------------------------------------------------------------- 보상·다음 행동 (저장 데이터가 있을 때)

func _show_rewards() -> void:
	# 스토리 분기 층 (33층): 처음 깼을 때 한 번 고름 → 저장 플래그
	var br: Dictionary = plan.get("branch", {})
	if not br.is_empty() and not GameState.has_flag(String(br["flag"])):
		var opts: Array = []
		for v: String in br["options"]:
			opts.append("branch_" + v)
		_hud.show_banner(tr("BRANCH_F%d_DESC" % floor_num), 6.0)
		_card_screen.show_menu(tr("BRANCH_F%d" % floor_num), opts)
		return
	# 이벤트 층 (23층 조난한 상단): 처음 깼을 때 용병 영입
	var ev: Dictionary = _tuning["floors"].get("events", {}).get(str(floor_num), {})
	if String(ev.get("kind", "")) == "recruit" and not GameState.has_flag(String(ev["flag"])):
		_show_recruit(ev)
		return
	if String(ev.get("kind", "")) in ["rescue", "clue"] and not GameState.has_flag(String(ev["flag"])):
		_show_event_story(ev)
		return
	if String(ev.get("kind", "")) == "cages" and not GameState.has_flag(String(ev["flag"])) and GameState.has_profile():
		# 처음 깼을 때만 사례금 (우리는 매번 나와서 회복용으로 쓸 수 있음)
		GameState.set_flag(String(ev["flag"]), str(cages_freed))
		var reward: int = cages_freed * int(ev.get("gold_per", 0))
		GameState.profile["gold"] = int(GameState.profile["gold"]) + reward
		_hud.show_banner(tr("CAGE_REWARD") % [cages_freed, cage_count(), reward], 4.0)
		print("[FloorStage] 포로 %d/%d명 해방 → 금화 %d" % [cages_freed, cage_count(), reward])
	var uids: Array = []
	for p: Player in party:
		uids.append(p.member_uid)
	_clear_info = GameState.on_floor_cleared(floor_num, uids, float(floor_buffs.get("wisdom_charm", 1.0)))
	if bool(_clear_info.get("hard_unlocked", false)):
		_hud.show_banner(tr("HARD_UNLOCKED"), 5.0)
	# 드래곤 재도전: 그 드래곤의 신화 세트 조각 (기획서 6-2, 8-2)
	if plan["type"] == "dragon" and not bool(_clear_info["first"]):
		var sh: Dictionary = Mythic.roll_shards(floor_num)
		if not sh.is_empty():
			_clear_info["shards"] = sh
			GameState.run["results"].append({"type": "shards", "set": sh["set"], "amount": sh["amount"], "grade": "C"})
			_hud.show_banner(tr("MYTHIC_SHARDS_GOT") % [tr("SET_" + String(sh["set"]).to_upper()), int(sh["amount"])], 4.0)
	# 드래곤 첫 처치 (이 난이도 슬롯에서 처음): 재전직용 망각의 성수 (전직기획 1-1)
	if plan["type"] == "dragon" and bool(_clear_info["first"]):
		var n: int = Advance.on_dragon_first_clear()
		var mat: String = Advance.readvance_item()
		GameState.run["results"].append({"type": "material", "id": mat, "amount": n, "grade": "C"})
		_hud.show_banner(tr("MATERIAL_GOT") % [tr("ITEM_" + mat.to_upper()), n], 4.0)
	# 처음 깬 층: 고른 카드와 따로 경험치팩 덤 (2026-11-28 테스트: 팩 카드를 고르면 손해라서)
	if bool(_clear_info["first"]):
		var bonus: Dictionary = CardRewards.first_clear_bonus(floor_num)
		if not bonus.is_empty():
			CardRewards.grant(bonus)
			GameState.run["results"].append(bonus)
			_clear_info["bonus"] = bonus
	# 카드 대신 뽑기코인 (2026-12-28): 다음 전투 전이나 로비·상점의 인형뽑기에서 씀
	_coins_got = Claw.grant_floor_coins(floor_num, String(plan["type"]), bool(_clear_info["first"]))
	GameState.run["results"].append_array(_coins_got)
	_apply_gold_charm()
	SaveManager.save_current()   # 층을 깨고 보상을 받은 뒤 자동 저장 (기획서 9-6)
	AudioBus.sfx("gold")
	rewards_done = true
	if not auto_battle:
		_show_clear_menu(true)
		return
	# 자동 반복: 받은 코인을 잠깐 보여 주고 이어서 (설정 '반복 중 결과 연출 생략'이면 바로)
	_hud.show_banner(", ".join(_coins_got.map(Claw.coin_text)), 2.0)
	var wait: float = 0.9
	var left: int = int(GameState.run.get("repeat_left", 1))
	if GameSettings.get_bool("skip_repeat_results") and (left == 0 or left > 1):
		wait = float(_tuning["settings"]["repeat_result_delay"])
	get_tree().create_timer(wait, true, false, true).timeout.connect(_continue_repeat)


## 황금 부적: 이 층에서 얻은 금화(상자·층 오브젝트)를 한 번 더
func _apply_gold_charm() -> void:
	if floor_buffs.has("gold_charm") and not _gold_bonus_done and GameState.has_profile():
		_gold_bonus_done = true
		var gained: int = int(GameState.profile["gold"]) - _gold_at_start
		var extra: int = roundi(float(maxi(0, gained)) * (float(floor_buffs["gold_charm"]) - 1.0))
		if extra > 0:
			GameState.profile["gold"] = int(GameState.profile["gold"]) + extra
			_hud.show_banner(tr("ITEM_GOLD_BONUS") % extra, 3.0)
			print("[FloorStage] 황금 부적: 금화 +%d" % extra)


## 자동 반복 (기획서 3-5): 반복 횟수가 남았고 가방이 안 찼으면 같은 층 다시
func _continue_repeat() -> void:
	var left: int = int(GameState.run.get("repeat_left", 1))
	if Collection.inventory_full():
		_end_repeat("RESULT_STOP_BAG")
	elif left == 0 or left > 1:
		if left > 1:
			GameState.run["repeat_left"] = left - 1
		_goto_floor(floor_num)
		return
	else:
		_end_repeat("RESULT_DONE")
	_go_lobby()


## 층을 깬 뒤 메뉴: 다음 층 / 인형뽑기 / 다시 하기 / 로비
func _show_clear_menu(first_time: bool) -> void:
	var options: Array = ["next", "claw", "retry", "lobby"] if floor_num < int(_tuning["floors"].get("max_floor", 20)) else ["claw", "retry", "lobby"]
	if Demo.is_last_floor(floor_num) and first_time:
		_hud.show_banner(tr("DEMO_END"), 8.0)   # 체험판 끝: 본편 안내
	var notes: Array = [tr("CLEAR_COINS") % ", ".join(_coins_got.map(Claw.coin_text))]
	if first_time:
		notes.append(_card_screen.play_clear(_clear_info))
	_card_screen.show_menu(tr("UI_STAGE_CLEAR") % floor_num, options, {"claw": tr("MENU_CLAW") % Claw.total_coins()}, notes)


func _open_claw() -> void:
	var cs: ClawScreen = ClawScreen.new()
	add_child(cs)
	cs.closed.connect(func() -> void:
		cs.queue_free()
		_show_clear_menu(false))


func _end_repeat(reason: String) -> void:
	if reason != "":
		GameState.run["stop_reason"] = reason
	GameState.run["auto"] = false


## 용병 후보: 서로 다른 직업 choices명, 등급 = 섹터 카드 등급 + grade_step (카드 최고 등급까지)
func make_recruits(ev: Dictionary) -> Array:
	var classes: Array = Collection.class_ids().duplicate()
	classes.shuffle()
	var base: String = CardRewards.sector_grade(floor_num)
	var grade: String = Grades.from_step(mini(Grades.step(base) + int(ev.get("grade_step", 1)), Grades.step(CardRewards.card_max(floor_num))))
	var out: Array = []
	for i: int in mini(int(ev.get("choices", 3)), classes.size()):
		out.append({"id": classes[i], "grade": grade})
	return out


func _show_recruit(ev: Dictionary) -> void:
	_recruits = make_recruits(ev)
	var opts: Array = []
	var labels: Dictionary = {}
	for i: int in _recruits.size():
		opts.append("recruit_%d" % i)
		labels["recruit_%d" % i] = tr("RECRUIT_PICK") % [Collection.char_name(_recruits[i]["id"]), _recruits[i]["grade"]]
	opts.append("recruit_decline")
	labels["recruit_decline"] = tr("RECRUIT_DECLINE") % int(ev.get("decline_gold", 0))
	_hud.show_banner(tr("RECRUIT_DESC"), 6.0)
	_card_screen.show_menu(tr("RECRUIT_TITLE"), opts, labels)


func _on_recruit(choice: String) -> void:
	var ev: Dictionary = _tuning["floors"]["events"][str(floor_num)]
	GameState.set_flag(String(ev["flag"]), choice.trim_prefix("recruit_"))
	if choice == "recruit_decline":
		var gold: int = int(ev.get("decline_gold", 0))
		GameState.profile["gold"] = int(GameState.profile["gold"]) + gold
		_hud.show_banner(tr("RECRUIT_GOLD") % gold, 3.0)
		AudioBus.sfx("gold")
		print("[FloorStage] 용병 거절 → 금화 %d" % gold)
	else:
		var r: Dictionary = _recruits[int(choice.trim_prefix("recruit_"))]
		Collection.add_char(String(r["id"]), String(r["grade"]))
		_hud.show_banner(tr("RECRUIT_JOINED") % Collection.char_name(r["id"]), 3.0)
		AudioBus.sfx("level_up")
		print("[FloorStage] 용병 영입: %s %s" % [r["id"], r["grade"]])
	_show_rewards()


## 3층 대장장이 구출·13층 성배 단서: 카드 전에 이야기 한 장 + 덤
func _show_event_story(ev: Dictionary) -> void:
	var labels: Dictionary = {}
	match String(ev["kind"]):
		"rescue":
			_event_gift = make_event_gift(ev)
			labels["event_ok"] = tr("EVENT_F3_TAKE") % [CardRewards.describe(_event_gift), Grades.label(_event_gift["grade"], true)]
		"clue":
			labels["event_ok"] = tr("EVENT_F13_TAKE") % int(ev.get("gold", 0))
	_hud.show_banner(tr("EVENT_F%d_DESC" % floor_num), 6.0)
	_card_screen.show_menu(tr("EVENT_F%d_TITLE" % floor_num), ["event_ok"], labels)


## 대장장이의 선물: 리더 직업의 무기, 등급 = 섹터 카드 등급 + grade_step (카드 최고 등급까지)
func make_event_gift(ev: Dictionary) -> Dictionary:
	var grade: String = Grades.from_step(mini(Grades.step(CardRewards.sector_grade(floor_num)) + int(ev.get("grade_step", 0)),
			Grades.step(CardRewards.card_max(floor_num))))
	var cls: String = leader.class_id if leader != null else "fighter"
	return {"type": "equip", "grade": grade, "count": 1, "kind": String(_tuning["class_weapon"].get(cls, "longsword"))}


func _on_event_ok() -> void:
	var ev: Dictionary = _tuning["floors"]["events"][str(floor_num)]
	GameState.set_flag(String(ev["flag"]), "done")
	match String(ev["kind"]):
		"rescue":
			var gift_gold: int = CardRewards.grant(_event_gift)
			if gift_gold > 0:
				_hud.show_banner(tr("BAG_FULL_TO_GOLD") % gift_gold, 4.0)
			if ev.has("tutorial"):
				GameState.set_flag(String(ev["tutorial"]), "pending")   # 로비에 돌아가면 합성 안내
			AudioBus.sfx("level_up")
			print("[FloorStage] 대장장이 선물: %s %s" % [_event_gift["kind"], _event_gift["grade"]])
		"clue":
			var gold: int = int(ev.get("gold", 0))
			GameState.profile["gold"] = int(GameState.profile.get("gold", 0)) + gold
			_hud.show_banner(tr("RECRUIT_GOLD") % gold, 3.0)
			AudioBus.sfx("gold")
	_show_rewards()


func _on_menu_chosen(choice: String) -> void:
	if choice.begins_with("recruit_"):
		_on_recruit(choice)
		return
	if choice == "event_ok":
		_on_event_ok()
		return
	if choice.begins_with("branch_"):
		GameState.set_flag(String(plan["branch"]["flag"]), choice.trim_prefix("branch_"))
		print("[FloorStage] 분기 선택: %s = %s" % [plan["branch"]["flag"], choice.trim_prefix("branch_")])
		_show_rewards()
		return
	match choice:
		"next":
			_goto_floor(floor_num + 1)
		"claw":
			_open_claw()
		"retry":
			_goto_floor(floor_num)
		"lobby":
			_go_lobby()


func _go_lobby() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	GameState.in_battle = false
	SaveManager.save_current()   # 로비로 돌아올 때 자동 저장
	get_tree().change_scene_to_file("res://scenes/ui/lobby.tscn")


func _exit_tree() -> void:
	SkillFx.clear_sheets()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	GameState.in_battle = false
