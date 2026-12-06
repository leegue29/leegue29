extends Node
## 밀린 전투 기능 점검: 패시브 6종(기획서 1-6), 직업 시너지(2-7), 드래곤 부위 파괴(6-1).
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/combat_extra_check.tscn

var _fails: int = 0
var _stage: FloorStage


func _ok(cond: bool, text: String) -> void:
	print("[CombatExtra] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	GameState.profile = {}
	_stage = _make_stage(2)
	_passives()
	_synergy()
	_stage.free()
	_parts()
	_boss_balance()
	print("[CombatExtra] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _make_stage(floor_num: int) -> FloorStage:
	GameState.current_floor = floor_num
	var st: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	st.floor_override = floor_num
	st.auto_waves = false
	add_child(st)
	return st


func _member(id: String, level: int, sub: bool = false) -> Player:
	var p: Player = Player.new()
	p.setup({"id": id, "class": Collection.class_of(id), "sub": sub, "level": level, "grade": "B"}, 0, _stage)
	_stage._actors.add_child(p)
	p.position = Vector2(300, 280)
	p.controls_enabled = false
	return p


func _passives() -> void:
	var f14: Player = _member("fighter", 14)
	var f15: Player = _member("fighter", 15)
	var squire: Player = _member("squire", 20, true)
	_ok(not f14.has_passive() and f15.has_passive() and not squire.has_passive(), "패시브는 Lv15부터, 하위 캐릭터는 없음")
	_ok(is_equal_approx(f15.poise, f14.poise * 1.2), "백전노장: 강인도 %.0f → %.0f" % [f14.poise, f15.poise])
	var m: Monster = _stage._monster_pool.acquire(true) as Monster
	m.spawn("1", Vector2(360, 280), 2)
	m.set_facing(-1)
	f15.hp = f15.max_hp
	var full: float = f15.passive_damage_mult(m, "physical")
	f15.hp = f15.max_hp / 2
	_ok(full == 1.0 and is_equal_approx(f15.passive_damage_mult(m, "physical"), 1.15), "백전노장: HP 50% 이하 공격 +15%")
	var pal: Player = _member("paladin", 15)
	_ok(is_equal_approx(pal.passive_damage_mult(m, "holy"), 1.1) and pal.passive_damage_mult(m, "physical") == 1.0, "신앙의 방패: 신성 피해 +10%")
	pal.mp = 0.0
	pal.facing = 1
	pal._set_state(Player.State.GUARD)
	pal.receive_hit({"damage": 5, "from_x": pal.position.x + 20.0, "attacker": m, "knockback": 0.0})
	_ok(pal.mp >= 4.0, "신앙의 방패: 가드하면 MP 회복 (%.0f)" % pal.mp)
	var elf: Player = _member("elf", 15)
	elf._start_dodge(Vector2.RIGHT)
	_ok(elf.consume_dodge_crit() and not elf.consume_dodge_crit(), "숲의 감각: 회피 뒤 다음 공격 한 번 치명타")
	elf.passive = elf.passive.duplicate()
	elf.passive["evade_chance"] = 1.0
	elf.invulnerable_until = 0.0
	var hp0: int = elf.hp
	var hit: Dictionary = {"damage": 50, "from_x": elf.position.x + 20.0, "attacker": m, "knockback": 0.0}
	elf.receive_hit(hit)
	_ok(elf.hp == hp0 and hit.get("evaded", false), "숲의 감각: 회피 판정이면 피해 없음")
	var d14: Player = _member("dwarf", 14)
	var d15: Player = _member("dwarf", 15)
	var hp_ratio: float = float(d15.max_hp) / float(Combat.member_stats(DataDB.get_row("class_base_stats", "class", "dwarf"), {"level": 15, "grade": "B"})["max_hp"])
	_ok(absf(hp_ratio - 1.15) < 0.01 and not d14.has_passive(), "강철 체질: HP ×%.2f" % hp_ratio)
	d15.passive = d15.passive.duplicate()
	d15.passive["poison_resist"] = 1.0
	d15.try_apply_status("poison", 3)
	d14.try_apply_status("poison", 3)
	_ok(not d15.status.has("poison") and d14.status.has("poison"), "강철 체질: 중독 저항")
	var mage: Player = _member("mage", 15)
	var mage14: Player = _member("mage", 14)
	_ok(is_equal_approx(mage._mp_regen, mage14._mp_regen * 1.5) and is_equal_approx(mage.cooldown_mult, 0.9), "마력 순환: MP 재생 ×1.5, 쿨타임 ×0.9")
	mage.mp = 999.0
	mage._set_state(Player.State.IDLE)
	var row: Dictionary = mage.skills["skill_1"]
	mage.try_skill("skill_1")
	var base_cd: float = DataDB.parse_number_at(row.get("cooldown", ""), 0, 1.0)
	_ok(is_equal_approx(float(mage.cooldowns["skill_1"]), base_cd * 0.9), "마력 순환: 스킬 쿨타임 %.1f → %.2f초" % [base_cd, mage.cooldowns["skill_1"]])
	var th: Player = _member("thief", 15)
	m.set_facing(-1)   # 몬스터가 왼쪽을 봄 → 오른쪽이 등
	th.position = m.position + Vector2(30, 0)
	var back: float = th.passive_damage_mult(m, "physical")
	th.position = m.position - Vector2(30, 0)
	var front: float = th.passive_damage_mult(m, "physical")
	_ok(is_equal_approx(back, 1.3) and front == 1.0, "그림자 걸음: 백어택 +30% (앞에서는 그대로)")
	var th14: Player = _member("thief", 14)
	_ok(is_equal_approx(th._speed.x, th14._speed.x * 1.1), "그림자 걸음: 이동 +10%")


func _synergy() -> void:
	var a: Dictionary = Synergy.compute(["mage", "mage", "fighter"])
	var b: Dictionary = Synergy.compute(["mage", "mage", "mage", "elf"])
	var c: Dictionary = Synergy.compute(["fighter", "paladin", "elf", "dwarf", "mage"])
	var d: Dictionary = Synergy.compute(["fighter", "paladin", "elf", "dwarf"])
	_ok(is_equal_approx(float(a["cooldown"]["mage"]), 0.9) and not a["cooldown"].has("fighter"), "같은 직업 2명: 쿨타임 ×0.9")
	_ok(is_equal_approx(float(b["cooldown"]["mage"]), 0.8), "같은 직업 3명: 쿨타임 ×0.8")
	_ok(is_equal_approx(float(c["element_taken"]), 0.9) and d["element_taken"] == 1.0, "5명 모두 다른 직업: 받는 속성 피해 ×0.9 (4명은 아님)")
	# 직업 쌍 시너지 (2026-12-06): 5명 파티는 모두 다른 직업 1줄 + 쌍 시너지 줄이 붙음
	var pairs: int = 0
	for pair: Dictionary in DataDB.get_tuning()["synergy"].get("pairs", []):
		var need: Array = pair["classes"]
		if need.all(func(cl: Variant) -> bool: return cl in ["fighter", "paladin", "elf", "dwarf", "mage"]):
			pairs += 1
	_ok(c["lines"].size() == 1 + pairs and a["lines"].size() == 1, "로비용 시너지 글: '%s'" % ", ".join(a["lines"] + c["lines"]))
	# 기본 파티(파이터·팔라딘·엘프·드워프·매직 유저) = 모두 다름
	var all_ok: bool = true
	for p: Player in _stage.party:
		all_ok = all_ok and is_equal_approx(p.element_taken_mult, 0.9)
	_ok(all_ok, "층의 기본 파티 5명 모두 다름 → 속성 피해 ×0.9")
	# 실제 피해: 속성 공격은 덜 아프고 물리는 그대로
	var m: Monster = _stage._monster_pool.acquire(true) as Monster
	m.spawn("1", Vector2(360, 280), 2)
	var p: Player = _stage.party[0]
	var raw: int = Combat.calc_damage(m.attack_value(), 1.0, p.effective_defense())
	p.invulnerable_until = 0.0
	p.passive = {}
	m.element = "fire"
	var hp0: int = p.hp
	_stage.enemy_attack(m, p, 1.0, {})
	var want: int = roundi(raw * 0.9)
	if p.team.has("taken"):   # 강철 전열(파이터+드워프) 받는 피해 감소도 같이 붙음
		want = maxi(1, roundi(want * (1.0 + float(p.team["taken"]))))
	_ok(hp0 - p.hp == want, "화염 공격 %d → %d" % [raw, hp0 - p.hp])


func _parts() -> void:
	var st: FloorStage = _make_stage(40)
	_stage = st
	st.boss.spawn_boss("silver_dragon", Vector2(400, 290), 40)
	var b: Boss = st.boss
	b.set_facing(-1)   # 왼쪽을 봄 → 오른쪽이 등(꼬리)
	_ok(b.parts.size() == 2, "실버 드래곤 부위 2곳: %s" % b.parts_text())
	var p: Player = st.party[0]
	p.controlled = true
	p.position = b.position + Vector2(40, 0)
	var hits: int = 0
	while not b.parts[1]["broken"] and hits < 400:
		b.invulnerable_until = 0.0
		st.deal_hit(p, b, {"coef": 3.0})
		hits += 1
	_ok(b.parts[1]["broken"] and not b.parts[0]["broken"] and b._sealed.has("circle"), "등 뒤에서 %d번 → 꼬리 파괴, 원형 공격 봉인" % hits)
	p.position = b.position - Vector2(40, 0)
	p.z = 0.0
	var front_hp: float = float(b.parts[0]["hp"])
	b.invulnerable_until = 0.0
	st.deal_hit(p, b, {"coef": 3.0})
	_ok(float(b.parts[0]["hp"]) == front_hp, "앞에서 땅에 선 채 치면 날개는 안 깎임")
	# 7-19: 스킬은 날개를 skill_mult만큼만, 점프 공격은 다 깎음
	var hp0: float = float(b.hp)
	b.invulnerable_until = 0.0
	st.deal_hit(p, b, {"coef": 3.0, "skill": "test"})
	var by_skill: float = front_hp - float(b.parts[0]["hp"])
	var dealt: float = hp0 - float(b.hp)
	_ok(is_equal_approx(by_skill, dealt * float(b.parts[0]["skill_mult"])), "스킬은 날개를 %.0f%%만 깎음 (%.0f/%.0f)" % [float(b.parts[0]["skill_mult"]) * 100.0, by_skill, dealt])
	var wing_hp: float = float(b.parts[0]["hp"])
	p.z = 20.0
	hp0 = float(b.hp)
	b.invulnerable_until = 0.0
	st.deal_hit(p, b, {"coef": 3.0})
	_ok(is_equal_approx(wing_hp - float(b.parts[0]["hp"]), hp0 - float(b.hp)), "점프 공격은 날개를 다 깎음")
	p.z = 0.0
	hits = 0
	while not b.parts[0]["broken"] and hits < 400:
		b.invulnerable_until = 0.0
		st.deal_hit(p, b, {"coef": 3.0, "skill": "test"})
		hits += 1
	_ok(b.parts[0]["broken"] and b._sealed.has("dive"), "스킬로 %d번 → 날개 파괴, 급강하 봉인" % hits)
	b.phase = 2
	var bad: int = 0
	for i: int in 200:
		b._pattern_cd.clear()
		b._pick_pattern()
		if String(b._pattern.get("kind", "")) in ["dive", "circle"]:
			bad += 1
	_ok(bad == 0, "봉인된 패턴은 200번 골라도 안 나옴")
	_ok(b.parts_text().count("✓") == 2, "HUD 글: %s" % b.parts_text())
	var g: FloorStage = st
	_stage = null
	g.free()
	var st2: FloorStage = _make_stage(19)
	st2.boss.spawn_boss("arachnes", Vector2(400, 290), 19)
	_ok(st2.boss.parts.size() == 1, "드래곤 하위 보스(아라크네스)는 1곳")
	st2.free()


## 7-13: AI 동료가 깊이 줄에 선 채로 큰 보스를 치는지, 보스 화상·독 배율, 보스별 밸런스 배율
func _boss_balance() -> void:
	var st: FloorStage = _make_stage(20)
	_stage = st
	st.boss.spawn_boss("green_dragon", Vector2(400, 290), 20)
	var b: Boss = st.boss
	var ai_cfg: Dictionary = DataDB.get_tuning()["ai"]
	var tol: float = float(ai_cfg["line_tolerance"])
	var widest: float = 0.0
	for v: Variant in ai_cfg["lane_offsets"]:
		widest = maxf(widest, absf(float(v)))
	_ok(widest + 3.0 <= tol and tol < float(DataDB.get_tuning().get("depth_tolerance", 12)),
			"깊이 줄(최대 %.0f + 멈춤 오차 3) ≤ 공격 줄 맞춤 %.0f < 판정 범위" % [widest, tol])
	# 가장 바깥 줄에 선 근접 동료도 거의 안 움직이는 보스를 침
	var p: Player = null
	for m: Player in st.party:
		if m != st.leader and not m.brain._ranged:
			p = m   # 근접 동료 (원거리는 멀리서 스킬 위주)
	p.controls_enabled = true
	p.position = b.position + Vector2(-26, -widest - 2.0)
	p.set_facing(1)
	p.brain._skill_timer = 99.0
	var swings: int = 0
	for i: int in 10:
		p.brain._attack_timer = 0.0
		if p.brain.think(0.1)["just"].has("attack_light"):
			swings += 1
	_ok(swings > 0, "옆 깊이 줄(%.0fpx)에 선 동료가 드래곤을 침 (%d/10)" % [widest + 2.0, swings])
	# 보스 화상·독: 최대 HP % 피해에 boss_dot_mult
	var mult: float = float(DataDB.get_tuning()["status"]["boss_dot_mult"])
	b.hp = b.max_hp
	b.invulnerable_until = 0.0
	b._on_dot(1000, "burn")
	_ok(b.max_hp - b.hp == roundi(1000.0 * mult), "보스 지속 피해 ×%.2f: 1000 → %d" % [mult, b.max_hp - b.hp])
	b.hp = 5
	b._on_dot(1000, "poison")
	_ok(b.is_dead and b.state == Monster.State.DEAD, "지속 피해로 쓰러져도 보스 쓰러짐 처리(DEAD)")
	var bal: Dictionary = DataDB.get_tuning()["balance"]
	var want: float = float(bal["boss_category_attack_mult"]["dragon"]) * float(bal["boss_mult"]["green_dragon"].get("attack", 1.0))
	_ok(is_equal_approx(b._balance_mult("attack"), want), "그린 드래곤 공격 배율 = 종류 × 보스별 (%.2f)" % want)
	# 7-14 어려움 추가 배율: 종류 × 보스별 × 난이도 종류별 × 난이도 보스별
	var old_diff: GameState.Difficulty = GameState.difficulty
	GameState.difficulty = GameState.Difficulty.HARD
	st.boss.spawn_boss("frost_troll", Vector2(400, 290), 35)
	var hard: Dictionary = bal["boss_difficulty_mult"]["2"]
	var want_hp: float = float(bal["boss_category_hp_mult"]["elite_boss"]) * float(bal["boss_mult"].get("frost_troll", {}).get("hp", 1.0)) 			* float(hard["elite_boss"].get("hp", 1.0)) * float(hard["frost_troll"].get("hp", 1.0))
	_ok(is_equal_approx(st.boss._balance_mult("hp"), want_hp) and want_hp > 1.0, "어려움 프로스트 트롤 HP 배율 %.2f" % want_hp)
	GameState.difficulty = old_diff
	_stage = null
	st.free()
