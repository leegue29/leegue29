class_name Player
extends BeltActor
## 파티원 한 명 (기획서 1-5, 1-6, 2-7). 리더(controlled)는 사람 입력, 나머지는 AiBrain이 같은 '입력'을 만든다.
## 이동·달리기, 약공격 4타 콤보, 강공격(콤보 파생), 대시 공격, 점프·점프 공격, 회피(무적), 가드(게이지),
## 잡기·던지기, 스킬 1~4(MP·쿨타임), 필살기(게이지 100), 상태이상, 강인도.

signal hp_changed(hp: int, max_hp: int)

enum State { IDLE, MOVE, RUN, ATTACK, JUMP, DODGE, GUARD, GRAB, SKILL, HURT, KNOCKDOWN, LOCKED, DEAD, VICTORY }

const SKILL_SLOTS: Array[String] = ["skill_1", "skill_2", "skill_3", "skill_4"]
const ACTIONS: Array[String] = ["move_left", "move_right", "attack_light", "attack_heavy", "jump", "dodge",
		"skill_1", "skill_2", "skill_3", "skill_4", "ultimate"]

var class_id: String = "fighter"   # 직업 (하위 캐릭터도 직업으로 묶임)
var char_id: String = "fighter"    # 캐릭터 이름 (squire 등)
var art_id: String = "fighter"     # 그림 id: 전직했으면 전직 그림(blademaster 등), 아니면 char_id
var is_sub: bool = false
var stance: String = "attack"     # AI 성향 (공격형·방어형·지원형, 기획서 2-7) — 동료·자동 전투일 때
var row: int = 1                  # 출진 줄 (1 근접 · 2 보조 · 3 후방) — 동료·자동 전투일 때 서는 자리와 역할
var member_uid: int = 0
var grade: String = "C"
var ring_element: String = ""
var level: int = 1
var party_index: int = 0
var state: State = State.IDLE
var stats: Dictionary = {}
var controlled: bool = false
var controls_enabled: bool = true
var brain: AiBrain
var stage: FloorStage
var move_bounds: Rect2 = Rect2(0, 0, 640, 360)

var mp: float = 0.0
var max_mp: int = 1
var ult: float = 0.0
var guard_gauge: float = 100.0
var poise: float = 0.0
var skills: Dictionary = {}       # 칸(skill_1 / ultimate ...) -> skills.csv 행
var cooldowns: Dictionary = {}    # 칸 -> 남은 초
var buffs: Dictionary = {}        # 스킬 id -> {until, cfg}
var counter: Dictionary = {}      # 반격 자세 {until, coef, element, stun, skill}
var status: StatusEffects
var skill_velocity: Vector2 = Vector2.ZERO
var elemental_toggle: bool = false
var grabbed: Monster = null
var passive: Dictionary = {}      # 열린 패시브 (tuning passives[직업], 기획서 1-6) — 비면 없음
var cooldown_mult: float = 1.0    # 스킬 쿨타임 배율 (패시브 마력 순환 × 직업 시너지)
var element_taken_mult: float = 1.0  # 받는 속성 피해 배율 (시너지: 모두 다른 직업)
var team: Dictionary = {}            # 직업 조합 시너지 효과 합 (Synergy.compute team, 2026-12-06)
var affinity_active: bool = false    # 이 스테이지에 유리한 직업이고 지금 조작 중 (피해·쿨타임 보너스)
var set_resist: Dictionary = {}       # 신화 2세트: 속성 → 저항 비율 (기획서 6-2)
var set_on_hit: Array = []            # 신화 3세트: 공격이 맞으면 [{status, stacks, chance, stack_cap, cooldown}]
var set_proc_next: Dictionary = {}    # 신화 3세트: 상태이상 → 다음에 걸 수 있는 시각 (clock)
var opts: Dictionary = {}             # 장비 추가 옵션 합계 {id: %} (기획서 2-1)
var uniques: Array = []               # 장비 고유 효과 id
var last_stand_ready: bool = false    # 방어구 고유: 이번 층에서 아직 안 썼으면 true
var _crit_ready_until: float = -1.0  # 숲의 감각: 회피 뒤 이 시각까지 다음 공격 치명타
var advance: String = ""             # 전직 id (전직기획 v1, "" = 전직 안 함)
var adv_bonus: Dictionary = {}        # 갈래 보정 {crit, poise, move, range, …} (class_advance.csv)
var adv_passive: Dictionary = {}      # 전직 패시브 (tuning advance.passives, 기본 패시브가 열려 있을 때)
var party_damage_bonus: float = 0.0   # 워로드 지휘관: 파티 주는 피해 + (층 시작 때 FloorStage가 넣음)
var item_taken_mult: float = 1.0      # 소모품 철벽의 물약: 받는 피해 배율 (층 시작 때 FloorStage가 넣음)
var shield_hp: int = 0                # 세인트 가디언 성역의 장벽 보호막
var _shield_until: float = -1.0
var _negate_until: float = -1.0       # 성역: 이 시각까지 피격 1회 무효
var _next_hit_mult: float = 1.0       # 그림자 은신: 다음 타격 배율 (한 번)
var _basic_hits: int = 0              # 검의 극의: 기본 공격 맞힌 수
var _shot_count: int = 0              # 롱보우 사격: 몇 번째 화살
var _elem_chain: Array[String] = []   # 원소 지배: 최근 스킬 속성
var damage_dealt: int = 0         # 통계 (테스트·결과 화면용)
var skills_cast: int = 0

var _cfg: Dictionary = {}
var _attacks: Dictionary = {}
var _combo_coefs: Array[float] = []
var _sprite: AnimatedSprite2D
var _art_scale: float = 1.0   # 고해상도 그림을 게임 크기로 줄이는 값 (HdArt)
var grade_fx: GradeFx   # 등급 필드 효과 (기획서 2-2)
var _attack_name: String = ""
var _attack_hit_done: bool = false
var _combo_index: int = 0
var _combo_queued: String = ""
var _combo_reset_timer: float = 0.0
var _state_timer: float = 0.0
var _state_limit: float = 0.0
var _dodge_dir: Vector2 = Vector2.ZERO
var _dodge_ready_at: float = 0.0
var _dodge_invuln: float = 0.25
var _dodge_cooldown: float = 0.8
var _air_attacked: bool = false
var _velocity: Vector2 = Vector2.ZERO
var _speed: Vector2 = Vector2(110, 70)
var _mp_regen: float = 3.0
var _last_tap: Dictionary = {"dir": 0, "time": -1.0}
var _intent: Dictionary = {"move": Vector2.ZERO, "just": {}, "guard": false, "run": false}
var _flash: float = 0.0
var _squash: Vector3 = Vector3(1, 1, 0)   # 눌림 [가로, 세로, 돌아오는 시간]
var _squash_t: float = 0.0


## build = Collection.member_build() 결과: {uid, id, class, sub, level, grade, weapon{kind,grade,enh}, armor{…}, ring{…, element}}
func setup(build: Dictionary, index: int, owner_stage: FloorStage) -> void:
	char_id = build["id"]
	class_id = build.get("class", char_id)
	art_id = Collection.art_for(char_id, String(build.get("advance", "")))
	is_sub = bool(build.get("sub", false))
	member_uid = int(build.get("uid", 0))
	level = int(build.get("level", 1))
	grade = String(build.get("grade", "C"))
	stance = String(build.get("stance", DataDB.get_tuning()["ai_stances"]["default"]))
	row = int(build.get("row", Collection.row_default(char_id)))
	party_index = index
	stage = owner_stage
	var tuning: Dictionary = DataDB.get_tuning()
	_cfg = tuning["player"]
	_attacks = tuning["attacks"]
	var class_row: Dictionary = DataDB.get_row("class_base_stats", "class", class_id)
	stats = Combat.member_stats(class_row, build)
	max_hp = stats["max_hp"]
	hp = max_hp
	max_mp = stats["max_mp"]
	mp = max_mp
	defense = stats["defense"]
	ring_element = stats["ring_element"]
	var sb: Dictionary = Mythic.bonuses(build)
	set_resist = sb["resist"]
	set_on_hit = sb["on_hit"]
	var armor: String = class_row.get("armor", "light")

	# 갑옷 무게 → 이동 속도·강인도 (data/armor_weights.csv)
	var armor_row: Dictionary = DataDB.get_row("armor_weights", "armor", armor)
	var speed_mult: float = DataDB.parse_multiplier(armor_row.get("move_speed", "100%"), 1.0)
	_speed = Vector2(float(_cfg["walk_speed"][0]), float(_cfg["walk_speed"][1])) * speed_mult
	poise = float(armor_row.get("poise", 0))
	_mp_regen = float(_cfg["mp_regen"]) * (float(_cfg["cloth_mp_regen_mult"]) if armor == "cloth" else 1.0)

	# 계수·회피 (data/common_actions.csv, 기획서 1-5)
	_combo_coefs = DataDB.parse_percent_list(DataDB.get_row("common_actions", "action", "light_combo").get("coef", ""))
	var dodge_note: String = DataDB.get_row("common_actions", "action", "dodge").get("note", "")
	_dodge_invuln = DataDB.parse_number_at(dodge_note, 0, float(_cfg["dodge_invuln_fallback"]))
	_dodge_cooldown = DataDB.parse_number_at(dodge_note, 1, float(_cfg["dodge_cooldown_fallback"]))
	guard_gauge = float(_cfg["guard_max"])

	# 스킬 (data/skills.csv): 해금 레벨, 마지막 스킬은 B 등급부터 (기획서 1-6), 하위 캐릭터는 앞쪽 2개만 (2-5)
	var unlock_all: bool = tuning["party"].get("unlock_all_skills", false)
	for row: Dictionary in DataDB.get_table("skills"):
		if row["class"] != class_id or row["slot"] == "passive":
			continue
		if is_sub and not row["slot"] in Collection.sub_skill_slots():
			continue
		var open: bool = int(row["unlock_level"]) <= level
		if row["slot"] == "skill_4" and Grades.step(grade) < Grades.step("B"):
			open = false
		if unlock_all or open:
			skills[row["slot"]] = row
			cooldowns[row["slot"]] = 0.0

	_setup_passive(unlock_all)
	_setup_advance(String(build.get("advance", "")))
	_setup_options()

	status = StatusEffects.new()
	status.freeze_guard = true
	status.dot_damage.connect(_on_dot)
	var hurt: Array = _cfg["hurtbox"]
	setup_body(Vector2(float(hurt[0]), float(hurt[1])), LAYER_PLAYER_HURT, LAYER_ENEMY_HURT)
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = Player.frames_for(art_id)
	_sprite.offset = _foot_offset("characters/%s/base" % art_id)
	_art_scale = art_scale(art_id)
	_sprite.scale = Vector2(_art_scale, _art_scale)
	_sprite.texture_filter = HdArt.filter_for("characters/%s/base" % art_id)
	_sprite.animation_finished.connect(_on_animation_finished)
	_sprite.frame_changed.connect(_on_frame_changed)
	body.add_child(_sprite)
	body.move_child(_sprite, 0)
	grade_fx = GradeFx.new()
	add_child(grade_fx)
	move_child(grade_fx, 0)   # 그림자 위, 캐릭터 그림(body) 아래
	grade_fx.setup(self, grade, _sprite)
	brain = AiBrain.new(self)
	_play("idle")
	print("[Party] %s(%s) %s Lv%d HP %d MP %d 물리 %.0f 마법 %.0f 신성 %.0f 방어 %.0f 강인도 %.0f 반지 %s 스킬 %s" % [
		char_id, class_id, grade, level, max_hp, max_mp, stats["phys_attack"], stats["magic_attack"], stats["holy_attack"],
		defense, poise, ring_element if ring_element != "" else "-", ", ".join(skills.keys())])


## 패시브 (기획서 1-6): 직업 캐릭터가 해금 레벨(skills.csv passive 행, 15)에 닿으면 열림. 하위 캐릭터는 없음 (2-5)
func _setup_passive(unlock_all: bool) -> void:
	passive = {}
	if is_sub:
		return
	for row: Dictionary in DataDB.get_table("skills"):
		if row["class"] == class_id and row["slot"] == "passive" and (unlock_all or int(row["unlock_level"]) <= level):
			passive = DataDB.get_tuning()["passives"].get(class_id, {})
	if passive.is_empty():
		return
	max_hp = roundi(float(max_hp) * float(passive.get("hp_mult", 1.0)))
	hp = max_hp
	poise *= float(passive.get("poise_mult", 1.0))
	_mp_regen *= float(passive.get("mp_regen_mult", 1.0))
	_speed *= float(passive.get("speed_mult", 1.0))
	cooldown_mult *= float(passive.get("cooldown_mult", 1.0))


## 전직 (전직기획 v1 3·4장): 갈래 보정, 상위 스킬·필살기 교체(열린 칸만), 전직 패시브(기본 패시브가 열려 있으면)
func _setup_advance(adv_id: String) -> void:
	advance = ""
	adv_bonus = {}
	adv_passive = {}
	if adv_id == "" or is_sub:
		return
	var row: Dictionary = DataDB.get_advance(adv_id)
	if row.is_empty() or row.get("class", "") != class_id:
		return
	advance = adv_id
	adv_bonus = stats.get("advance_bonus", {})
	poise *= 1.0 + adv("poise")
	_speed *= 1.0 + adv("move")
	cooldown_mult *= maxf(0.5, 1.0 + adv("cooldown"))
	_mp_regen *= 1.0 + adv("mp_regen")
	for s: Dictionary in DataDB.get_advance_skills(advance):
		var slot: String = String(s["slot"])
		if not skills.has(slot):
			continue   # 기본 공격·패시브 행, 아직 안 열린 칸
		var base: Dictionary = skills[slot]
		var effect: String = ""
		if String(s.get("coef", "")) != "":
			var hits: int = int(s["hits"]) if String(s.get("hits", "")) != "" else 1
			effect = "%s%%" % String(s["coef"]) + (" × %d회" % hits if hits > 1 else "")
		skills[slot] = {"class": class_id, "id": s["id"], "slot": slot, "unlock_level": base.get("unlock_level", "1"),
				"element": String(s["element"]) if String(s.get("element", "")) != "" else String(base.get("element", "physical")),
				"effect": effect, "mp": base.get("mp", "0"),
				"cooldown": String(s["cooldown"]) if String(s.get("cooldown", "")) != "" else String(base.get("cooldown", "")),
				"base_skill": s.get("base_skill", ""), "advanced": true}
	if not passive.is_empty():
		adv_passive = DataDB.get_tuning().get("advance", {}).get("passives", {}).get(advance, {})
	poise *= float(adv_passive.get("poise_mult", 1.0))
	cooldown_mult *= float(adv_passive.get("cooldown_mult", 1.0))
	_mp_regen *= float(adv_passive.get("mp_regen_mult", 1.0))
	stats["crit_rate"] = float(stats["crit_rate"]) + float(adv_passive.get("crit", 0.0))


## 갈래 보정 값 (없으면 0)
func adv(key: String) -> float:
	return float(adv_bonus.get(key, 0.0))


## 전투 거리 띠: 전직하면 갈래 띠 (class_advance.csv), 아니면 직업 띠 (tuning combat_range.class_band)
func band() -> String:
	if advance != "":
		return String(DataDB.get_advance(advance).get("band", "melee"))
	return String(DataDB.get_tuning().get("combat_range", {}).get("class_band", {}).get(class_id, "melee"))


## AI가 적과 두는 거리 (px): 갈래 사거리가 있으면 그 값, 아니면 띠 거리
func band_distance() -> float:
	if advance != "":
		var r: String = String(DataDB.get_advance(advance).get("range", ""))
		if r != "":
			return float(r)
	return float(DataDB.get_tuning().get("combat_range", {}).get("bands", {}).get(band(), {}).get("distance", 0))


## 기본 공격 투사체 설정 (전직하면 tuning advance.basic_shot[갈래], 없으면 근접). 비면 쏘지 않음
func shot_cfg() -> Dictionary:
	if advance != "":
		return DataDB.get_tuning().get("advance", {}).get("basic_shot", {}).get(advance, {})
	return DataDB.get_tuning().get("combat_range", {}).get("basic_shot", {}).get(class_id, {})


## 사거리 배율 (레인저 사거리 +25%)
func range_mult() -> float:
	return 1.0 + adv("range") + float(adv_passive.get("range", 0.0))


## 폭발 범위 배율 (봄바디어 +25%)
func blast_mult() -> float:
	return 1.0 + adv("blast_radius") + float(adv_passive.get("blast_radius", 0.0))


## 치유량 배율 (세인트 가디언 +20%)
func heal_mult() -> float:
	return 1.0 + adv("heal")


## 디버프 지속 시간 배율 (섀도우 캐스터 +20%)
func debuff_time_mult() -> float:
	return 1.0 + adv("debuff_time")


## 회피 확률 (숲의 감각 + 윈드 댄서 갈래 보정)
func evade_chance() -> float:
	return float(passive.get("evade_chance", 0.0)) + adv("evade")


## 치명타 확률 (어쌔신 급소 찌르기: 보스에게 +15%)
func crit_rate_vs(target: Node2D) -> float:
	var r: float = float(stats["crit_rate"])
	if target is Monster and (target as Monster).is_boss:
		r += float(adv_passive.get("boss_crit", 0.0))
	return r


## 그림자 은신: 다음 타격 배율 (쓰면 1로)
func consume_next_hit() -> float:
	var m: float = _next_hit_mult
	_next_hit_mult = 1.0
	return m


func set_next_hit(mult: float) -> void:
	_next_hit_mult = maxf(_next_hit_mult, mult)


func add_shield(amount: int, duration: float) -> void:
	shield_hp = maxi(shield_hp, amount)
	_shield_until = clock + duration


func set_negate(duration: float) -> void:
	_negate_until = clock + duration


## 원소 지배: 다른 원소 스킬을 연속 elem_chain번째로 쓰면 계수 +elem_chain_bonus (쓰면 처음부터)
func elem_chain_mult(element: String) -> float:
	var need: int = int(adv_passive.get("elem_chain", 0))
	if need <= 0 or element in ["physical", "none", ""]:
		return 1.0
	if not _elem_chain.is_empty() and _elem_chain[-1] == element:
		_elem_chain.clear()
	_elem_chain.append(element)
	if _elem_chain.size() >= need:
		_elem_chain.clear()
		return 1.0 + float(adv_passive.get("elem_chain_bonus", 0.0))
	return 1.0


## 기본 공격이 맞았을 때 (검의 극의: 5타마다 검기)
func on_basic_hit(target: Node2D) -> void:
	var every: int = int(adv_passive.get("auto_wave_every", 0))
	if every <= 0:
		return
	_basic_hits += 1
	if _basic_hits % every == 0:
		stage.spawn_projectile({"shooter": self, "pos": position + Vector2(14 * facing, 0), "velocity": Vector2(320.0 * facing, 0),
				"radius": 10.0, "life": 0.3, "shape": "crescent", "color": Color.html("a0c8ff"), "pierce": true,
				"hit": {"coef": float(adv_passive.get("auto_wave_coef", 1.0)), "element": "physical", "skill": "sword_mastery",
					"stagger": 20, "knockback": 30.0 * facing, "hitstop": 0.03, "shake": 1.0}})


## 장비 추가 옵션 중 능력치 밖의 것 (강인도·쿨타임·MP 회복·고유 효과)
func _setup_options() -> void:
	opts = stats.get("opts", {})
	uniques = stats.get("uniques", [])
	poise *= 1.0 + float(opts.get("poise", 0)) / 100.0
	cooldown_mult *= 1.0 - float(opts.get("cooldown", 0)) / 100.0
	_mp_regen *= 1.0 + float(opts.get("mp_regen", 0)) / 100.0
	last_stand_ready = "last_stand" in uniques
	if "ult_start" in uniques:
		ult = float(EquipOptions.unique_cfg("ult_start")["value"])


## 내가 때릴 때 장비 옵션 피해 배율 (스킬·보스·반지 속성·빈사 적)
func option_damage_mult(target: Monster, element: String, skill: String) -> float:
	if opts.is_empty() and uniques.is_empty():
		return 1.0
	var m: float = 1.0
	if skill != "":
		m += float(opts.get("skill_dmg", 0)) / 100.0
	if target is Boss:
		m += float(opts.get("boss_dmg", 0)) / 100.0
	if ring_element != "" and element == ring_element:
		m += float(opts.get("elem_dmg", 0)) / 100.0
	if "execute" in uniques:
		var u: Dictionary = EquipOptions.unique_cfg("execute")
		if float(target.hp) <= float(target.max_hp) * float(u["threshold"]):
			m += float(u["value"]) / 100.0
	return m


func has_passive() -> bool:
	return not passive.is_empty()


## 내가 때릴 때 피해 배율 (백전노장 HP 50% 이하 공격 +15%, 신앙의 방패 신성 +10%, 그림자 걸음 백어택 +30%)
func passive_damage_mult(target: Node2D, element: String) -> float:
	if passive.is_empty():
		return advance_damage_mult(target, element)
	var m: float = 1.0
	if passive.has("low_hp_attack") and float(hp) <= float(max_hp) * float(passive["low_hp_ratio"]):
		m += float(passive["low_hp_attack"])
	if passive.has("holy_damage") and element == "holy":
		m += float(passive["holy_damage"])
	if passive.has("backstab_damage") and target is BeltActor and is_behind(target as BeltActor):
		m += float(passive["backstab_damage"])
	return m * advance_damage_mult(target, element)


## 전직 피해 배율: 갈래 보정(신성·암흑·속성 피해, 백어택) + 전직 패시브(화염, 표식, 디버프 걸린 적, 드래곤 보호막)
func advance_damage_mult(target: Node2D, element: String) -> float:
	if advance == "":
		return 1.0
	var m: float = 1.0
	if element == "holy":
		m += adv("holy_damage")
	if element == "dark":
		m += adv("dark_damage")
	if element == "fire":
		m += float(adv_passive.get("fire_damage", 0.0))
	if not element in ["physical", "none", "", "poison"]:
		m += adv("element_damage")
	if target is BeltActor and is_behind(target as BeltActor):
		m += adv("back_attack")
	var mon: Monster = target as Monster
	if mon != null:
		if mon.mark_mult() > 1.0:
			m += float(adv_passive.get("mark_damage", 0.0))
		if mon.status.has_any():
			m += float(adv_passive.get("debuffed_damage", 0.0))
		if mon is Boss and (mon as Boss).shield_active:
			m += float(adv_passive.get("shield_damage", 0.0))
	return m


## 직업 조합 시너지 + 스테이지 유리한 직업(조작 중) 피해 배율
func team_damage_mult(element: String) -> float:
	var m: float = 1.0 + float(team.get("damage", 0.0)) + float(team.get(element + "_damage", 0.0)) + party_damage_bonus
	if element != "physical" and element != "none":
		m += float(team.get("elem_damage", 0.0))
	if affinity_active:
		m *= float(Synergy.affinity_cfg().get("leader_damage_mult", 1.0))
	return m * buff_value("damage_mult", 1.0)   # 팔라딘 세이크리드 오라 (2026-12-06)


## 시너지 효과를 이 캐릭터에 (층 시작 때 한 번)
func apply_team(effects: Dictionary) -> void:
	team = effects
	cooldown_mult *= maxf(0.5, 1.0 + float(effects.get("cooldown", 0.0)))
	_mp_regen *= 1.0 + float(effects.get("mp_regen", 0.0))
	stats["crit_rate"] = float(stats["crit_rate"]) + float(effects.get("crit", 0.0))


## 대상의 등 뒤에 있는지 (대상이 보는 쪽의 반대편)
func is_behind(target: BeltActor) -> bool:
	return (position.x - target.position.x) * float(target.facing) < 0.0


## 숲의 감각: 회피한 뒤 다음 공격 한 번은 치명타 (쓰면 사라짐)
func consume_dodge_crit() -> bool:
	if clock <= _crit_ready_until:
		_crit_ready_until = -1.0
		return true
	return false


## 상태이상 걸기 (강철 체질: 중독 저항)
func try_apply_status(id: String, stacks: int) -> void:
	if id == "poison" and randf() < float(passive.get("poison_resist", 0.0)):
		return
	status.apply(id, stacks)


## 스킬 계수 배율: 하위 캐릭터 70% (2-5), 등급 보너스 (2-1: A 4번째 스킬 +15%, SS 필살기 +30%, SSS 전 스킬 +15%)
func skill_coef_mult(slot: String) -> float:
	var m: float = Collection.sub_ratio("skills") if is_sub else 1.0
	var g: int = Grades.step(grade)
	if slot == "skill_4" and g >= Grades.step("A"):
		m *= 1.15
	if slot == "ultimate" and g >= Grades.step("SS"):
		m *= 1.3
	if g >= Grades.step("SSS"):
		m *= 1.15
	if advance != "" and not skills.get(slot, {}).get("advanced", false):   # 전직: 상위 스킬로 안 바뀐 스킬 ×1.15
		m *= float(DataDB.get_advance_rule("other_skill_mult", "1"))
	return m


## 필살기 게이지 충전 배율 (S 등급부터 +15%)
func ult_gain_mult() -> float:
	return (1.15 if Grades.step(grade) >= Grades.step("S") else 1.0) * (1.0 + float(opts.get("ult_gain", 0)) / 100.0)


## 고해상도 그림은 촘촘한 만큼 줄여 그림 (게임 안 크기는 같음)
static func art_scale(id: String) -> float:
	return 1.0 / HdArt.px("characters/%s/base" % id)


static func _foot_offset(key: String) -> Vector2:
	var info: Dictionary = HdArt.info(key)
	if info.is_empty():
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprite_meta.json"))
		info = meta.get(key, {})
	var cell: float = info.get("cell", 96)
	var foot: Array = info.get("foot", [cell / 2.0, cell])
	return Vector2(cell / 2.0 - float(foot[0]), cell / 2.0 - float(foot[1]))


# ---------------------------------------------------------------- 입력

func _human_intent() -> Dictionary:
	var just: Dictionary = {}
	if controls_enabled:
		for a: String in ACTIONS:
			if GameInput.just(a):   # 컨트롤러 LB 조합 = 스킬·필살기
				just[a] = true
	return {
		"move": Input.get_vector("move_left", "move_right", "move_up", "move_down") if controls_enabled else Vector2.ZERO,
		"just": just,
		"guard": controls_enabled and _guard_input(),
		"run": false,
	}


var _guard_latched: bool = false


## 가드: 누르고 있기(기본) 또는 토글(설정 '가드 토글', 기획서 9-5)
func _guard_input() -> bool:
	if not GameSettings.get_bool("guard_toggle"):
		_guard_latched = false
		return Input.is_action_pressed("guard")
	if Input.is_action_just_pressed("guard"):
		_guard_latched = not _guard_latched
	return _guard_latched


func _just(action: String) -> bool:
	return _intent["just"].has(action)


# ---------------------------------------------------------------- 매 프레임

func _physics_process(delta: float) -> void:
	clock += delta
	_state_timer += delta
	_flash = maxf(0.0, _flash - delta)
	if state == State.DEAD:
		update_body_height()
		return
	_tick_resources(delta)
	if status.update(delta, max_hp) and state in [State.IDLE, State.MOVE, State.RUN, State.ATTACK]:
		_enter_hurt(0.0)
	if status.is_locked() and state != State.LOCKED and state != State.KNOCKDOWN:
		_set_state(State.LOCKED)
		_play("hurt")
	# 자동 전투면 리더도 AI가 조작 (기획서 3-5)
	_intent = _human_intent() if controlled and not stage.auto_battle else brain.think(delta)
	var input: Vector2 = _intent["move"]
	var speed: Vector2 = _speed * status.speed_mult() * buff_value("speed_mult", 1.0)

	match state:
		State.IDLE, State.MOVE:
			_velocity = _ground_move(Vector2(input.x * speed.x, input.y * speed.y), delta)
			set_facing(signi(roundi(input.x * 10.0)))
			_check_run_tap()
			if state != State.RUN:
				var want: State = State.MOVE if input != Vector2.ZERO else State.IDLE
				if want != state:
					_set_state(want)
					_play("walk" if want == State.MOVE else "idle")
				if state == State.MOVE:
					_sync_walk_speed()
				if not _try_grab(input):
					_read_actions(input)
		State.RUN:
			_velocity = _ground_move(Vector2(input.x * speed.x * float(_cfg["run_mult"]), input.y * speed.y), delta)
			if signi(roundi(input.x * 10.0)) != facing:
				_to_idle()
			elif _just("attack_light") or _just("attack_heavy"):
				_start_attack("dash_attack")
			else:
				_read_actions(input)
		State.ATTACK:
			_velocity = _velocity.move_toward(Vector2.ZERO, 600.0 * delta)
			_read_combo_input()
			_check_attack_hits()
		State.JUMP:
			_velocity = Vector2(input.x * speed.x, input.y * speed.y * 0.6)
			if not _air_attacked:
				set_facing(signi(roundi(input.x * 10.0)))
			z_velocity -= float(_cfg["gravity"]) * delta
			z += z_velocity * delta
			if not _air_attacked and _just("attack_light"):
				_air_attacked = true
				_start_attack("jump_attack")
				state = State.JUMP
			if _attack_name == "jump_attack":
				_check_attack_hits()
			if z <= 0.0:
				_land()
		State.DODGE:
			_velocity = _dodge_dir * float(_cfg["dodge_speed"])
			if _state_timer >= float(_cfg["dodge_time"]):
				_to_idle()
		State.GUARD:
			_velocity = Vector2.ZERO
			if not _intent["guard"]:
				_to_idle()
			elif _just("dodge") and clock >= _dodge_ready_at:
				_start_dodge(input)
		State.GRAB:
			_velocity = Vector2.ZERO
			if grabbed == null or grabbed.is_dead:
				_release_grab()
				_to_idle()
			elif _just("attack_light") or _just("attack_heavy"):
				_throw(input)
			elif _state_timer >= float(_cfg["grab_hold"]):
				_release_grab()
				_to_idle()
			else:
				grabbed.position = position + Vector2(20.0 * facing, 1.0)
				grabbed.z = 8.0
		State.SKILL:
			_velocity = skill_velocity
			if _state_timer >= _state_limit:
				skill_velocity = Vector2.ZERO
				_to_idle()
		State.HURT, State.LOCKED:
			_velocity = _velocity.move_toward(Vector2.ZERO, 500.0 * delta)
			if state == State.LOCKED:
				if not status.is_locked():
					_to_idle()
			elif _state_timer >= _state_limit:
				_to_idle()
		State.KNOCKDOWN:
			_velocity = _velocity.move_toward(Vector2.ZERO, 300.0 * delta)
			z_velocity -= float(_cfg["gravity"]) * delta
			z = maxf(0.0, z + z_velocity * delta)
			if _state_timer >= float(_cfg["knockdown_time"]):
				_to_idle()
		State.VICTORY:
			_velocity = Vector2.ZERO

	position += _velocity * delta
	position.x = clampf(position.x, move_bounds.position.x, move_bounds.end.x)
	position.y = clampf(position.y, move_bounds.position.y, move_bounds.end.y)
	update_body_height()
	_sprite.flip_h = facing < 0
	queue_redraw()


## 미끄러운 바닥(24층 얼음 다리)이면 원하는 속도까지 천천히 바뀜
func _ground_move(want: Vector2, delta: float) -> Vector2:
	if stage.ground_accel <= 0.0:
		return want
	return _velocity.move_toward(want, stage.ground_accel * delta)


func _tick_resources(delta: float) -> void:
	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_index = 0
	mp = minf(float(max_mp), mp + _mp_regen * delta)
	for slot: String in cooldowns:
		cooldowns[slot] = maxf(0.0, float(cooldowns[slot]) - delta)
	if state != State.GUARD:
		guard_gauge = minf(float(_cfg["guard_max"]), guard_gauge + float(_cfg["guard_regen"]) * delta)
	for id: String in buffs.keys():
		if clock >= float(buffs[id]["until"]):
			buffs.erase(id)


func _set_state(s: State) -> void:
	state = s
	_state_timer = 0.0


# ---------------------------------------------------------------- 행동 시작

func _read_actions(input: Vector2) -> void:
	for slot: String in SKILL_SLOTS:
		if _just(slot) and try_skill(slot):
			return
	if _just("ultimate") and try_skill("ultimate"):
		return
	if _just("dodge") and clock >= _dodge_ready_at:
		_start_dodge(input)
	elif _just("jump"):
		_start_jump()
	elif _intent["guard"]:
		_set_state(State.GUARD)
		_play("guard")
	elif _just("attack_heavy"):
		_start_attack("heavy")
	elif _just("attack_light"):
		# 4타가 끊긴 채(스킬·피격 등) 남아 있으면 1타부터 다시
		if _combo_index >= _combo_coefs.size():
			_combo_index = 0
		_start_attack("attack_%d" % (_combo_index + 1))


## 같은 방향을 빠르게 두 번 누르면 달리기
func _check_run_tap() -> void:
	var dir: int = 0
	if _just("move_left"):
		dir = -1
	elif _just("move_right"):
		dir = 1
	if _intent.get("run", false) and _intent["move"].x != 0.0:
		dir = signi(roundi(_intent["move"].x * 10.0))
		_last_tap = {"dir": dir, "time": clock}
	if dir == 0:
		return
	if int(_last_tap["dir"]) == dir and clock - float(_last_tap["time"]) <= float(_cfg["double_tap"]):
		_set_state(State.RUN)
		_play("dash")
	_last_tap = {"dir": dir, "time": clock}


func _read_combo_input() -> void:
	if _attack_name.begins_with("attack_") and _combo_index < _combo_coefs.size():
		if _just("attack_light"):
			_combo_queued = "attack_%d" % (_combo_index + 1)
		elif _just("attack_heavy"):
			_combo_queued = "heavy"
	if _attack_hit_done:
		for slot: String in SKILL_SLOTS + ["ultimate"]:
			if _just(slot) and try_skill(slot):
				return
		if _just("dodge") and clock >= _dodge_ready_at:
			_start_dodge(_intent["move"])


func _start_attack(attack_name: String) -> void:
	close_hitbox()
	_sound("swing")
	_attack_name = attack_name
	_attack_hit_done = false
	_combo_queued = ""
	if attack_name.begins_with("attack_"):
		_combo_index = int(attack_name.substr(7))
		_combo_reset_timer = 0.0
	else:
		_combo_index = 0
	if attack_name != "jump_attack":
		_set_state(State.ATTACK)
		set_facing(signi(roundi(float(_intent["move"].x) * 10.0)))
		_velocity = Vector2(float(_attacks[attack_name]["lunge"]) * 8.0 * facing, 0)
		if _is_shot(attack_name):
			_velocity = Vector2.ZERO   # 쏘는 기본 공격은 앞으로 내딛지 않음 (원거리가 보스 몸 아래로 밀려 들어가던 원인)
	_state_timer = 0.0
	_play(attack_name)


func _check_attack_hits() -> void:
	if _attack_name == "":
		return
	var atk: Dictionary = _attacks[_attack_name]
	for target: BeltActor in collect_hits():
		stage.deal_hit(self, target, {
			"coef": _attack_coef(atk), "element": ring_element if ring_element != "" else "physical",
			"knockback": float(atk["knockback"]) * facing, "knockdown": atk.get("knockdown", false),
			"stagger": float(atk.get("stagger", 20)), "hitstop": float(atk["hitstop"]), "shake": float(atk["shake"]),
		})


func _attack_coef(atk: Dictionary) -> float:
	var parts: PackedStringArray = String(atk["coef"]).split(":")
	var coefs: Array[float] = DataDB.parse_percent_list(DataDB.get_row("common_actions", "action", parts[0]).get("coef", ""))
	var index: int = int(parts[1]) if parts.size() > 1 else 0
	return coefs[index] if index < coefs.size() else 1.0


func _on_frame_changed() -> void:
	if _attack_name == "" or not _attacks.has(_attack_name):
		return
	var atk: Dictionary = _attacks[_attack_name]
	# 대신 쓰는 동작은 프레임이 적을 수 있어서 마지막 앞 프레임까지로 맞춤
	var hit_frame: int = mini(int(atk["hit_frame"]), maxi(0, _sprite.sprite_frames.get_frame_count(_sprite.animation) - 2))
	if _sprite.frame == hit_frame and _fire_basic_shot(atk):
		pass   # 중·원거리 직업: 기본 공격이 투사체
	elif _sprite.frame == hit_frame:
		open_hitbox(atk["hitbox"])
	elif _sprite.frame == hit_frame + 1:
		close_hitbox()
		_attack_hit_done = true
		if _combo_queued != "" and state == State.ATTACK:
			_start_attack(_combo_queued)


func _is_shot(attack_name: String) -> bool:
	var cr: Dictionary = DataDB.get_tuning().get("combat_range", {})
	return not shot_cfg().is_empty() and attack_name in cr.get("shot_attacks", [])


## 중·원거리 직업의 기본 공격 투사체 (2026-12-06, tuning combat_range.basic_shot). 쏘면 true
func _fire_basic_shot(atk: Dictionary) -> bool:
	var cr: Dictionary = DataDB.get_tuning().get("combat_range", {})
	var shot: Dictionary = shot_cfg()
	if shot.is_empty() or not _attack_name in cr.get("shot_attacks", []):
		return false
	var element: String = String(shot.get("element", ring_element if ring_element != "" else "physical"))
	if ring_element != "":
		element = ring_element
	var life: float = float(shot["life"]) * range_mult()   # 레인저 사거리 +25%
	var vel: Vector2 = Vector2(float(shot["speed"]) * facing, 0)
	if shot.get("lob", false):   # 봄바디어 포탄: 사거리 안 가장 가까운 적 자리에 떨어짐
		var reach: float = float(shot["speed"]) * life
		var t: Node2D = stage.nearest_enemy(position, reach)
		var land: Vector2 = t.position if t != null else position + Vector2(reach * facing, 0)
		vel = (land - position) / life
	_shot_count += 1
	var every: int = int(shot.get("pierce_every", 0))
	stage.spawn_projectile({"shooter": self, "pos": position + Vector2(14 * facing, 0),
			"velocity": vel, "radius": float(shot.get("radius", 8)), "lob": shot.get("lob", false),
			"explode": float(shot.get("explode", 0)) * blast_mult(), "pierce": every > 0 and _shot_count % every == 0,
			"life": life, "shape": String(shot.get("shape", "arrow")), "color": Color.html(String(shot.get("color", "ffffff"))),
			"hit": {"coef": _attack_coef(atk) * float(shot.get("coef_mult", 1.0)), "element": element,
				"knockback": float(atk["knockback"]) * 0.5 * facing, "knockdown": atk.get("knockdown", false),
				"stagger": float(atk.get("stagger", 20)), "hitstop": float(atk["hitstop"]) * 0.6, "shake": float(atk["shake"]) * 0.5}})
	return true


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
			if _combo_index >= _combo_coefs.size() or not _attack_name.begins_with("attack_"):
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


## 효과음 (조작하는 리더만 — 동료 넷의 휘두르는 소리까지 내면 시끄러움)
func _sound(event_name: String) -> void:
	if controlled:
		AudioBus.sfx(event_name)


func _start_jump() -> void:
	_sound("jump")
	_set_state(State.JUMP)
	z_velocity = float(_cfg["jump_velocity"])
	_air_attacked = false
	_play("jump_up")
	squash("jump")


func _land() -> void:
	z = 0.0
	z_velocity = 0.0
	close_hitbox()
	_attack_name = ""
	_to_idle()
	_play("jump_land")
	squash("land")


func _start_dodge(input: Vector2) -> void:
	_dodge_dir = input.normalized() if input != Vector2.ZERO else Vector2(facing, 0)
	set_facing(signi(roundi(_dodge_dir.x * 10.0)))
	_dodge_ready_at = clock + _dodge_cooldown
	set_invulnerable(_dodge_invuln)
	close_hitbox()
	_attack_name = ""
	_combo_queued = ""
	_sound("dodge")
	if passive.get("crit_after_dodge", false) or adv_passive.get("crit_after_dodge", false):
		_crit_ready_until = clock + float(adv_passive.get("crit_window", passive.get("crit_window", 3.0)))
	if adv_passive.has("dodge_speed"):   # 바람의 춤: 회피 뒤 잠깐 이동 +30%
		add_buff("wind_dance", float(adv_passive.get("dodge_speed_time", 1.5)), {"speed_mult": float(adv_passive["dodge_speed"])})
	_set_state(State.DODGE)
	_play("dodge")


func _to_idle() -> void:
	_set_state(State.IDLE)
	close_hitbox()
	_attack_name = ""
	if _sprite.animation != "jump_land" or not _sprite.is_playing():
		_play("idle")


# ---------------------------------------------------------------- 스킬

func can_use_skill(slot: String) -> bool:
	if not skills.has(slot) or is_dead:
		return false
	if slot == "ultimate":
		return ult >= 100.0
	return float(cooldowns.get(slot, 0.0)) <= 0.0 and mp >= float(skills[slot].get("mp", 0))


func try_skill(slot: String) -> bool:
	if not can_use_skill(slot):
		return false
	var row: Dictionary = skills[slot]
	if slot == "ultimate":
		ult = 0.0
	else:
		mp -= float(row.get("mp", 0))
		cooldowns[slot] = DataDB.parse_number_at(row.get("cooldown", ""), 0, 1.0) * cooldown_mult * float(Skills.cfg(row["id"]).get("cooldown_mult", 1.0)) 				* (float(Synergy.affinity_cfg().get("leader_cooldown_mult", 1.0)) if affinity_active else 1.0)
	close_hitbox()
	_attack_name = ""
	_combo_queued = ""
	_set_state(State.SKILL)
	skill_velocity = Vector2.ZERO
	var kind: String = String(Skills.cfg(row["id"]).get("kind", ""))
	if slot == "ultimate":
		_play("special")
	elif kind in ["melee", "circle", "dash", "teleport"]:
		_play("attack_4" if kind != "dash" else "dash_attack")
	elif kind == "counter":
		_play("guard")
	else:
		_play("cast")
	skills_cast += 1
	_state_limit = Skills.cast(self, row)
	stage.on_skill_cast(self, row)
	return true


func add_buff(id: String, duration: float, c: Dictionary) -> void:
	buffs[id] = {"until": clock + duration, "cfg": c}


func has_buff(id: String) -> bool:
	return buffs.has(id)


## 모든 버프에서 같은 이름의 값을 곱함
func buff_value(key: String, default: float) -> float:
	var v: float = default
	for id: String in buffs:
		var c: Dictionary = buffs[id]["cfg"]
		if c.has(key):
			v *= float(c[key])
	return v


## 모든 버프에서 같은 이름의 값을 더함 (반격 계수 등)
func buff_sum(key: String) -> float:
	var v: float = 0.0
	for id: String in buffs:
		v += float(buffs[id]["cfg"].get(key, 0.0))
	return v


func effective_defense() -> float:
	return defense * buff_value("defense_mult", 1.0)


func heal(amount: int) -> void:
	if is_dead:
		return
	hp = mini(max_hp, hp + amount)
	hp_changed.emit(hp, max_hp)
	stage.show_number(self, amount, "heal")


func gain_ult(amount: float) -> void:
	ult = minf(100.0, ult + amount * ult_gain_mult())


# ---------------------------------------------------------------- 잡기·던지기

func _try_grab(input: Vector2) -> bool:
	if input.x == 0.0:
		return false
	var r: Array = _cfg["grab_range"]
	for t: Node2D in stage.enemies():
		var m: Monster = t as Monster
		if not m.can_be_grabbed():
			continue
		var dx: float = m.position.x - position.x
		if signf(dx) == signf(input.x) and absf(dx) <= float(r[0]) and absf(m.position.y - position.y) <= float(r[1]):
			grabbed = m
			m.set_grabbed(true)
			set_facing(signi(roundi(dx)))
			_set_state(State.GRAB)
			_play("grab")
			_sprite.pause()
			_sprite.frame = 1
			return true
	return false


func _throw(input: Vector2) -> void:
	var dir: int = signi(roundi(input.x * 10.0)) if input.x != 0.0 else facing
	set_facing(dir)
	var coef: float = DataDB.parse_percent_list(DataDB.get_row("common_actions", "action", "grab").get("coef", "150%"))[0]
	grabbed.throw(self, dir * float(_cfg["throw_speed"]), {"coef": coef, "element": "physical",
			"knockdown": true, "stagger": 60, "hitstop": 0.08, "shake": 3.0, "knockback": 60.0 * dir})
	grabbed = null
	_play("grab")   # 하위 캐릭터는 grab 동작이 없어 attack_1로 (예전엔 직접 play해서 에러)
	_sprite.frame = mini(3, _sprite.sprite_frames.get_frame_count(_sprite.animation) - 1)
	_set_state(State.SKILL)
	_state_limit = 0.35


func _release_grab() -> void:
	if grabbed != null and not grabbed.is_dead:
		grabbed.set_grabbed(false)
	grabbed = null


# ---------------------------------------------------------------- 맞았을 때

## hit = {damage, element, from_x, knockback, knockdown, stagger, attacker}
func receive_hit(hit: Dictionary) -> void:
	if is_invulnerable() or state == State.VICTORY:
		return
	# 성역: 피격 1회 무효
	if hit.get("attacker", null) != null and clock < _negate_until:
		_negate_until = -1.0
		stage.show_number(self, 0, "miss")
		return
	# 숲의 감각·윈드 댄서: 적 공격을 일정 확률로 흘림 (지형 피해는 못 피함)
	if hit.get("attacker", null) != null and randf() < evade_chance():
		hit["evaded"] = true
		stage.show_number(self, 0, "miss")
		return
	var from_front: bool = signf(float(hit["from_x"]) - position.x) == float(facing) or float(hit["from_x"]) == position.x
	var attacker: Node2D = hit.get("attacker", null)
	# 반격 자세 (패리 카운터·이지스 리플렉트)
	if not counter.is_empty() and clock < float(counter["until"]) and from_front:
		if attacker != null and is_instance_valid(attacker):
			var c_hit: Dictionary = {"coef": counter["coef"], "element": counter["element"], "stagger": 80,
					"knockback": 120.0 * facing, "knockdown": true, "hitstop": 0.12, "shake": 4.0}
			stage.deal_hit(self, attacker, c_hit)
			if counter.get("stun", false):
				attacker.status.apply("stun")
		stage.spawn_fx({"kind": "burst", "pos": position + Vector2(12 * facing, 0), "radius": 18.0, "color": Color(1, 1, 0.7), "life": 0.25})
		counter = {}
		return
	# 가드 (앞에서 온 공격만)
	if state == State.GUARD and from_front:
		guard_gauge -= float(hit["damage"]) * float(_cfg["guard_drain_mult"])
		_velocity = Vector2(float(hit.get("knockback", 0.0)) * 0.3, 0)
		stage.spawn_fx({"kind": "burst", "pos": position + Vector2(10 * facing, 0), "radius": 10.0, "color": Color(0.7, 0.85, 1), "life": 0.15})
		_sound("guard")
		if passive.has("guard_mp"):
			mp = minf(float(max_mp), mp + float(passive["guard_mp"]))   # 신앙의 방패: 가드하면 MP 회복
		if guard_gauge <= 0.0:
			guard_gauge = 0.0
			_sound("guard_break")
			status.apply("stun")
			_set_state(State.LOCKED)
			_play("hurt")
			print("[Party] %s 가드 파괴" % class_id)
		return
	var dmg: int = int(hit["damage"])
	if team.has("taken"):   # 직업 조합 시너지 (강철 전열)
		dmg = maxi(1, roundi(dmg * (1.0 + float(team["taken"]))))
	if hit.get("element", "physical") == "physical":
		dmg = roundi(dmg * buff_value("phys_taken_mult", 1.0))
	if not set_resist.is_empty():
		dmg = roundi(dmg * Mythic.resist_mult(set_resist, String(hit.get("element", ""))))
	dmg = roundi(dmg * status.consume_freeze_bonus())
	if opts.has("dmg_taken"):
		dmg = roundi(dmg * (1.0 - float(opts["dmg_taken"]) / 100.0))
	dmg = roundi(dmg * buff_value("taken_mult", 1.0) * float(adv_passive.get("self_taken", 1.0)) * item_taken_mult)   # 전장의 함성, 수호 서약, 철벽의 물약
	dmg = _guardian_share(dmg)
	if shield_hp > 0 and clock < _shield_until:   # 성역의 장벽 보호막
		var absorbed: int = mini(shield_hp, dmg)
		shield_hp -= absorbed
		dmg -= absorbed
	var thorns: float = buff_sum("thorns")
	if thorns > 0.0 and attacker != null and is_instance_valid(attacker):   # 룬 강철: 맞으면 반격
		stage.deal_hit(self, attacker, {"coef": thorns, "element": "physical", "skill": "rune_steel", "stagger": 10, "hitstop": 0.02, "shake": 0.5})
	# 방어구 고유 효과: 층마다 한 번, 쓰러질 피해를 HP 1로 버팀
	if last_stand_ready and dmg >= hp and hp > 1:
		last_stand_ready = false
		dmg = hp - 1
		set_invulnerable(float(EquipOptions.unique_cfg("last_stand").get("invuln", 1.0)))
		print("[Party] %s 버티기 (방어구 고유 효과)" % class_id)
	hp = maxi(0, hp - dmg)
	hp_changed.emit(hp, max_hp)
	stage.show_number(self, dmg, "player")
	gain_ult(float(_cfg["ult_gain_hurt"]))
	_flash = 0.1
	_release_grab()
	if hp <= 0:
		_die()
		return
	var knock_immune: bool = buff_value("knockback_immune", 1.0) != 1.0 or has_buff("stone_skin")
	if hit.get("knockdown", false) and not knock_immune:
		close_hitbox()
		_attack_name = ""
		_set_state(State.KNOCKDOWN)
		z_velocity = 120.0
		_velocity = Vector2(float(hit.get("knockback", 0.0)), 0)
		set_invulnerable(float(_cfg["knockdown_time"]) + 0.3)
		_play("knockdown")
	elif float(hit.get("stagger", 0.0)) > poise and state != State.SKILL:
		set_facing(signi(roundi(float(hit["from_x"]) - position.x)))
		_enter_hurt(0.0 if knock_immune else float(hit.get("knockback", 0.0)))
	# 강인도가 더 높으면 경직 없이 맞기만 함 (슈퍼아머)


## 수호 서약: 근처 세인트 가디언이 받는 피해의 일부를 대신 받음. 남은 피해를 돌려줌
func _guardian_share(dmg: int) -> int:
	if dmg <= 0:
		return dmg
	for a: Player in stage.allies():
		if a == self or a.is_dead or not a.adv_passive.has("guard_share"):
			continue
		if a.position.distance_to(position) > float(a.adv_passive.get("guard_radius", 120)):
			continue
		var share: int = roundi(float(dmg) * float(a.adv_passive["guard_share"]))
		if share > 0:
			a.take_shared(share)
			return dmg - share
	return dmg


## 다른 아군 대신 받는 피해 (경직·넘어짐 없음, 자기 받는 피해 감소는 적용)
func take_shared(amount: int) -> void:
	if is_dead or is_invulnerable():
		return
	var dmg: int = maxi(1, roundi(float(amount) * float(adv_passive.get("self_taken", 1.0))))
	if last_stand_ready and dmg >= hp:
		dmg = hp - 1
	hp = maxi(1, hp - dmg)
	hp_changed.emit(hp, max_hp)
	stage.show_number(self, dmg, "player")


func _enter_hurt(knockback: float) -> void:
	close_hitbox()
	_attack_name = ""
	_combo_queued = ""
	_combo_index = 0
	z = 0.0
	z_velocity = 0.0
	_set_state(State.HURT)
	_state_limit = float(_cfg["hurt_stun"])
	set_invulnerable(float(_cfg["invuln_after_hurt"]))
	_velocity = Vector2(knockback, 0)
	_play("hurt")
	squash("hurt")


func _on_dot(amount: int, _status: String) -> void:
	if is_dead:
		return
	hp = maxi(0, hp - amount)
	hp_changed.emit(hp, max_hp)
	stage.show_number(self, amount, "dot")
	if hp <= 0:
		_die()


func _die() -> void:
	is_dead = true
	close_hitbox()
	_release_grab()
	status.clear_all()
	_set_state(State.DEAD)
	_play("death")
	died.emit(self)


## 불사조 깃털: 쓰러진 뒤 되살아남 (HP 비율, 잠깐 무적)
func revive(hp_ratio: float, invuln: float = 2.0) -> void:
	if not is_dead:
		return
	is_dead = false
	hp = maxi(1, roundi(float(max_hp) * hp_ratio))
	hp_changed.emit(hp, max_hp)
	set_invulnerable(invuln)
	_set_state(State.IDLE)
	_play("idle")


func celebrate() -> void:
	if is_dead:
		return
	_set_state(State.VICTORY)
	controls_enabled = false
	_play("victory")


## 하위 캐릭터는 동작 그림이 5개뿐이라 없는 동작은 비슷한 것으로 대신함
const ANIM_FALLBACK: Dictionary = {
	"attack_3": "attack_1", "attack_4": "attack_2", "heavy": "attack_2", "jump_attack": "attack_1",
	"dash_attack": "attack_1", "grab": "attack_1", "jump_up": "idle", "jump_air": "idle", "jump_land": "idle",
	"dodge": "hurt", "guard": "idle", "knockdown": "hurt", "death": "hurt", "victory": "idle",
	"special": "cast", "dash": "walk",
}


func _play(anim: String) -> void:
	var name: String = anim
	if not _sprite.sprite_frames.has_animation(name):
		name = ANIM_FALLBACK.get(anim, "idle")
	if _sprite.sprite_frames.has_animation(name):
		_sprite.speed_scale = 1.0   # 걷기 속도 맞춤이 다른 동작(공격 타이밍)에 남지 않게
		if anim.begins_with("attack_"):
			_sprite.speed_scale = buff_value("attack_speed", 1.0)   # 바람 정령 빙의
		_sprite.play(name)
	else:
		push_warning("[Party] %s: 없는 동작 %s" % [char_id, anim])


## 동작별 초당 프레임을 조절값대로 (같은 SpriteFrames를 여러 캐릭터가 같이 쓰므로 한 번만)
## 캐릭터 동작 그림 (한 번 읽으면 보관 — 층마다 다시 읽으면 5명에 약 0.18초 멈춤)
static var _frames_cache: Dictionary = {}
static var _frames_loading: Dictionary = {}   # 로비에서 뒤로 불러오는 중인 캐릭터


static func _frames_path(id: String) -> String:
	return HdArt.path("res://assets/characters/%s/%s_frames.tres" % [id, id])


## 로비에서 출진 명단의 동작 그림을 뒤에서(스레드) 미리 불러 둠
static func warm_frames(ids: Array) -> void:
	for id: Variant in ids:
		var s: String = String(id)
		if _frames_cache.has(s) or _frames_loading.has(s) or not ResourceLoader.exists(_frames_path(s)):
			continue
		if ResourceLoader.load_threaded_request(_frames_path(s)) == OK:
			_frames_loading[s] = true


static func frames_for(id: String) -> SpriteFrames:
	if not _frames_cache.has(id):
		var f: SpriteFrames
		if _frames_loading.has(id):
			_frames_loading.erase(id)
			f = ResourceLoader.load_threaded_get(_frames_path(id)) as SpriteFrames
		else:
			f = load(_frames_path(id))
		Player.tune_frames(f)
		_frames_cache[id] = f
	return _frames_cache[id]


static func tune_frames(frames: SpriteFrames) -> void:
	if frames == null or frames.has_meta("anim_tuned"):
		return
	frames.set_meta("anim_tuned", true)
	var fps: Dictionary = DataDB.get_tuning()["animation"]["fps"]
	for anim: String in fps:
		if frames.has_animation(anim):
			frames.set_animation_speed(anim, float(fps[anim]))


## 걷기 동작 속도를 실제 이동 속도에 맞춤 (느려지면 발도 느리게 — 미끄러져 보이지 않게)
func _sync_walk_speed() -> void:
	var range_: Array = DataDB.get_tuning()["animation"]["walk_scale"]
	var ratio: float = _velocity.length() / maxf(_speed.length(), 1.0)
	_sprite.speed_scale = clampf(ratio * 1.25, float(range_[0]), float(range_[1]))


## 점프·착지·피격 때 잠깐 눌렸다 돌아옴 (발밑 기준으로 늘어남)
func squash(kind: String) -> void:
	var v: Array = DataDB.get_tuning()["animation"]["squash"].get(kind, [])
	if v.size() < 3:
		return
	_squash = Vector3(float(v[0]), float(v[1]), float(v[2]))
	_squash_t = _squash.z


func _process(delta: float) -> void:
	if _squash_t > 0.0:
		_squash_t = maxf(0.0, _squash_t - delta)
		var k: float = ease(_squash_t / _squash.z, 2.0)
		_sprite.scale = Vector2(lerpf(1.0, _squash.x, k), lerpf(1.0, _squash.y, k)) * _art_scale
	var c: Color = status.tint() if status else Color.WHITE
	if _flash > 0.0:
		var fl: float = 1.3 if GameSettings.get_bool("reduce_flash") else 2.2   # 접근성: 번쩍임 줄이기
		c = Color(fl, fl, fl)
	if state == State.DODGE or (is_invulnerable() and state not in [State.DEAD, State.KNOCKDOWN]):
		c.a = 0.55 if (Time.get_ticks_msec() / 60) % 2 == 0 else 1.0
	_sprite.modulate = c
	if grade_fx != null:
		grade_fx.sync(_sprite, delta)


func _draw() -> void:
	super._draw()
	if controlled and not is_dead:
		# 리더 표시: 머리 위 작은 삼각형
		var y: float = -72.0 - z
		draw_colored_polygon(PackedVector2Array([Vector2(-4, y - 5), Vector2(4, y - 5), Vector2(0, y)]), Color(1, 0.9, 0.3))
