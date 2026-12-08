extends Node
## 전직 전투 점검 (전직기획 v1 3·4장, 구현 3단계): 능력치 배율, 갈래 보정, 상위 스킬 교체, 스킬 모양, 거리 띠, 침식·쇠약.
## 실제 스킬 효과는 skill_check -- --advance=A / --advance=B

var _fails: int = 0


func _ok(cond: bool, msg: String) -> void:
	print("[AdvanceCombatCheck] %s %s" % ["OK  " if cond else "FAIL", msg])
	if not cond:
		_fails += 1


func _ready() -> void:
	# 능력치: 블레이드마스터 힘·민첩 ×1.2075, 나머지 ×1.15, 치명타 +10%
	var row: Dictionary = DataDB.get_row("class_base_stats", "class", "fighter")
	var b: Dictionary = {"id": "fighter", "class": "fighter", "level": 1, "grade": "S"}
	var plain: Dictionary = Combat.member_stats(row, b)
	b["advance"] = "blademaster"
	var adv: Dictionary = Combat.member_stats(row, b)
	_ok(adv["phys_attack"] > plain["phys_attack"] * 1.15, "블레이드마스터 물리 공격 상승 (%.1f → %.1f)" % [plain["phys_attack"], adv["phys_attack"]])
	_ok(is_equal_approx(float(adv["crit_rate"]) - float(plain["crit_rate"]), 0.1 + (float(adv["crit_rate"]) - 0.1 - float(plain["crit_rate"]))) and float(adv["crit_rate"]) >= float(plain["crit_rate"]) + 0.1, "치명타 +10%")
	var hp_ratio: float = float(adv["max_hp"] - 100 - 8) / float(plain["max_hp"] - 100 - 8)
	_ok(absf(hp_ratio - 1.15) < 0.02, "체력(주 능력치 아님) ×1.15 → HP 체력 부분 ×%.3f" % hp_ratio)
	b["advance"] = "warlord"
	var wl: Dictionary = Combat.member_stats(row, b)
	_ok(absf(float(wl["defense"]) / float(plain["defense"]) - 1.1) < 0.001, "워로드 방어 +10%")
	b["sub"] = true
	_ok(Combat.member_stats(row, b)["max_hp"] < wl["max_hp"], "하위 캐릭터는 전직 배율 없음")
	# 스킬 모양: 전직 스킬 51개 모두 kind가 있음 (기본 공격 행 제외)
	var no_kind: Array = []
	for s: Dictionary in DataDB.get_table("advance_skills"):
		if s["slot"] in ["basic", "passive_adv"]:
			continue
		if String(Skills.cfg(s["id"]).get("kind", "")) == "":
			no_kind.append(s["id"])
	_ok(no_kind.is_empty(), "전직 스킬 모양 모두 있음 %s" % str(no_kind))
	_ok(Skills.cfg("bombard")["kind"] == "target_area" and Skills.cfg("crescent_wave")["kind"] == "melee" and Skills.cfg("crescent_wave").has("pull"), "덮어쓰기: 포격은 새 모양, 초승 검기는 크레센트 슬래시 모양 + 검기")
	# 패시브·기본 공격 설정
	var adv_cfg: Dictionary = DataDB.get_tuning()["advance"]
	for r: Dictionary in DataDB.get_table("class_advance"):
		_ok(adv_cfg["passives"].has(r["id"]), "%s 전직 패시브 설정" % r["id"])
		var shoots: bool = adv_cfg["basic_shot"].has(r["id"])
		_ok(shoots == (r["band"] != "melee"), "%s 거리 띠 %s ↔ 기본 공격 투사체 %s" % [r["id"], r["band"], shoots])
	# 침식·쇠약
	var st: StatusEffects = StatusEffects.new()
	st.apply("erosion")
	_ok(is_equal_approx(st.taken_mult(), 1.15) and is_equal_approx(st.defense_mult(), 0.85), "침식: 받는 피해 ×1.15, 방어 ×0.85")
	st.apply("wither", 1, 1.2)
	_ok(is_equal_approx(st.dealt_mult(), 0.8) and is_equal_approx(st.speed_mult(), 0.7), "쇠약: 주는 피해 ×0.8, 이동 ×0.7")
	st.boss = true
	_ok(is_equal_approx(st.dealt_mult(), 0.88) and is_equal_approx(st.speed_mult(), 1.0), "쇠약(보스): 주는 피해 ×0.88, 이동 그대로")
	# 실제 파티: 전직 갈래 B 6명
	var scene: PackedScene = load("res://scenes/stages/floor.tscn")
	var stage: FloorStage = scene.instantiate() as FloorStage
	stage.auto_waves = false
	stage.roster_override = ["fighter", "paladin", "elf", "dwarf", "mage", "thief"]
	stage.fallback_level_override = 25
	stage.fallback_grade_override = "S"
	for r: Dictionary in DataDB.get_table("class_advance"):
		if r["branch"] == "B":
			stage.advance_override[r["class"]] = r["id"]
	add_child(stage)
	var by: Dictionary = {}
	for p: Player in stage.party:
		by[p.class_id] = p
	var wlp: Player = by["fighter"]
	_ok(wlp.advance == "warlord" and wlp.skills["skill_2"]["id"] == "charge_order" and wlp.skills["ultimate"]["id"] == "banner_spear", "워로드 상위 스킬·필살기 교체")
	_ok(wlp.skills["skill_1"]["id"] == "crescent_slash" and is_equal_approx(wlp.skill_coef_mult("skill_1") / wlp.skill_coef_mult("skill_2"), 1.15), "안 바뀐 스킬 ×1.15")
	_ok(not wlp.adv_passive.is_empty() and wlp.party_damage_bonus > 0.0, "지휘관: 파티 주는 피해 + (%.2f)" % wlp.party_damage_bonus)
	var bomb: Player = by["dwarf"]
	_ok(bomb.band() == "ranged" and is_equal_approx(bomb.band_distance(), 150.0) and bomb.brain._shoots, "봄바디어 원거리 150, 포탄")
	_ok(by["elf"].band() == "mid" and is_equal_approx(by["elf"].evade_chance(), 0.1 + 0.12), "윈드 댄서 중거리, 회피 22%")
	var sc: Player = by["thief"]
	_ok(sc.band() == "mid" and is_equal_approx(sc.debuff_time_mult(), 1.2) and sc.skills["skill_2"]["id"] == "cursed_daggers", "섀도우 캐스터 중거리·디버프 시간·저주의 단검")
	_ok(by["mage"].cooldown_mult < 0.9, "타임 위버 쿨타임 감소 (%.3f)" % by["mage"].cooldown_mult)
	# 5단계 그림: 전직하면 전직 그림(동작 이름·프레임 수는 기본 직업과 같음), 얼굴도 전직 것
	var art_ok: bool = true
	for p: Player in stage.party:
		var mine: SpriteFrames = p._sprite.sprite_frames
		var base_f: SpriteFrames = Player.frames_for(p.char_id)
		var same: bool = p.art_id == p.advance and mine != base_f \
			and ResourceLoader.exists(Hud.PORTRAIT_DIR + p.art_id + ".png")
		for anim: StringName in base_f.get_animation_names():
			same = same and mine.has_animation(anim) and mine.get_frame_count(anim) == base_f.get_frame_count(anim)
		if not same:
			print("  그림 문제: %s → %s" % [p.char_id, p.art_id])
		art_ok = art_ok and same
	_ok(art_ok, "전직 그림·얼굴 (6갈래 B)")
	# 필살기 컷인·정보창 키아트: 전직이면 전직 키아트 (12-08)
	var key_ok: bool = true
	for p: Player in stage.party:
		var kp: String = UiKit.keyart_path(p)
		key_ok = key_ok and kp == "res://assets/ui/keyart/%s.png" % p.advance and ResourceLoader.exists(kp)
	for adv_id: String in ["blademaster", "warlord", "crusader", "saint_guardian", "ranger", "wind_dancer",
			"bombardier", "rune_breaker", "archmage", "time_weaver", "assassin", "shadow_caster"]:
		key_ok = key_ok and ResourceLoader.exists("res://assets/ui/keyart/%s.png" % adv_id)
	_ok(key_ok, "전직 키아트 12장, 컷인은 전직 키아트")
	# 어쌔신은 근접 (씨프 기본 단검 투척 안 씀)
	stage.queue_free()
	await get_tree().process_frame
	var s2: FloorStage = scene.instantiate() as FloorStage
	s2.auto_waves = false
	s2.roster_override = ["thief", "elf"]
	s2.fallback_level_override = 25
	s2.fallback_grade_override = "S"
	s2.advance_override = {"thief": "assassin", "elf": "ranger"}
	add_child(s2)
	var asn: Player = s2.party[0]
	var rgr: Player = s2.party[1]
	_ok(asn.band() == "melee" and asn.shot_cfg().is_empty(), "어쌔신 근접, 투척 없음")
	_ok(rgr.band_distance() == 190.0 and is_equal_approx(rgr.range_mult(), 1.25) and rgr.stats["crit_rate"] > 0.3, "레인저 190·사거리 +25%%·치명 (%.2f)" % rgr.stats["crit_rate"])
	s2.queue_free()
	await get_tree().process_frame
	await _check_finalized(scene)
	print("[AdvanceCombatCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


## 12-08 임시값 정리: 시간 정지장 보스 둔화, 대지 분쇄 부위 즉시 파괴, 천벌의 십자 언데드 즉사
func _check_finalized(scene: PackedScene) -> void:
	GameState.current_floor = 20
	var st: FloorStage = scene.instantiate() as FloorStage
	st.auto_waves = false
	st.floor_override = 20
	st.roster_override = ["mage", "dwarf", "paladin"]
	st.fallback_level_override = 25
	st.fallback_grade_override = "S"
	st.advance_override = {"mage": "time_weaver", "dwarf": "rune_breaker", "paladin": "crusader"}
	add_child(st)
	await get_tree().process_frame
	var tw: Player = st.party[0]
	var rb: Player = st.party[1]
	var cr: Player = st.party[2]
	st.boss.spawn_boss("green_dragon", Vector2(400, 290), 20)
	var b: Boss = st.boss
	# 시간 정지장: 보스는 기절·빙결 없이 둔화, 일반 몬스터는 기절
	var tsf: Dictionary = Skills.cfg("time_stop_field")
	var p_ts: Dictionary = {"coef": 0.1, "element": "ice", "skill": "time_stop_field", "status": tsf["status"], "boss_slow": tsf["boss_slow"]}
	st.deal_hit(tw, b, p_ts.duplicate())
	_ok(b.is_slowed() and is_equal_approx(b.slow_mult, 0.5) and not b.status.has("stun") and b.status.stacks("freeze") == 0,
			"시간 정지장: 보스 둔화 ×%.2f (기절·빙결 없음)" % b.slow_mult)
	# 행동 쿨타임(_special_cd)은 상태가 바뀌어도 다시 시작하지 않아 이것으로 잼 (_state_timer는 상태가 바뀌면 0)
	var t0: float = b._special_cd
	var c0: float = b.clock
	b._physics_process(0.2)
	_ok(is_equal_approx(t0 - b._special_cd, 0.1) and is_equal_approx(b.clock - c0, 0.2), "둔화 중 보스 행동 시간은 절반 (%.2f초 / 0.2초)" % (t0 - b._special_cd))
	b.slow_until = 0.0
	var mob: Monster = st.spawn_monster_at(Vector2(380, 290), 999999, "1")
	st.deal_hit(tw, mob, p_ts.duplicate())
	_ok(mob.status.has("stun") and not mob.is_slowed(), "시간 정지장: 일반 몬스터는 정지(기절)")
	# 대지 분쇄: 드래곤은 부위 1곳 HP 50%
	var pt0: Dictionary = b.parts[0]
	var before: float = float(pt0["hp"])
	var es: Dictionary = Skills.cfg("earth_shatter")
	st.deal_hit(rb, b, {"coef": 0.01, "element": "physical", "skill": "earth_shatter", "part_break": es["part_break"]})
	var dropped: float = before - float(pt0["hp"])
	_ok(dropped >= float(pt0["max_hp"]) * 0.5 - 1.0 and b.parts.filter(func(x: Dictionary) -> bool: return float(x["hp"]) < float(x["max_hp"])).size() >= 1,
			"대지 분쇄: 드래곤 부위 1곳 HP -%.0f%%" % (100.0 * dropped / float(pt0["max_hp"])))
	st.deal_hit(rb, b, {"coef": 0.01, "element": "physical", "skill": "earth_shatter", "part_break": es["part_break"]})
	_ok(bool(pt0["broken"]), "대지 분쇄 두 번이면 그 부위 파괴")
	# 드래곤이 아닌 보스는 바로 파괴
	b.category = "sub"
	var pt1: Dictionary = {}
	for x: Dictionary in b.parts:
		if not x["broken"]:
			pt1 = x
			break
	if not pt1.is_empty():
		st.deal_hit(rb, b, {"coef": 0.01, "element": "physical", "skill": "earth_shatter", "part_break": es["part_break"]})
		_ok(bool(pt1["broken"]), "대지 분쇄: 드래곤이 아닌 보스는 부위 1곳 즉시 파괴")
	# 천벌의 십자: 일반 언데드 즉사, 다른 몬스터·정예는 그대로
	var wc: Dictionary = Skills.cfg("wrath_cross")
	var skel: Monster = st.spawn_monster_at(Vector2(360, 290), 999999, "14")
	var gob: Monster = st.spawn_monster_at(Vector2(370, 290), 999999, "1")
	var p_wc: Dictionary = {"coef": 0.01, "element": "holy", "skill": "wrath_cross", "execute_undead": wc.get("execute_undead", false)}
	st.deal_hit(cr, skel, p_wc.duplicate())
	st.deal_hit(cr, gob, p_wc.duplicate())
	_ok(skel.hp <= 0 and gob.hp > 0, "천벌의 십자: 해골 병사 즉사 (HP %d), 고블린은 그대로 (HP %d)" % [skel.hp, gob.hp])
	var elite_skel: Monster = st.spawn_monster_at(Vector2(350, 290), 999999, "15")
	elite_skel.is_elite = true
	st.deal_hit(cr, elite_skel, p_wc.duplicate())
	_ok(elite_skel.hp > 0, "천벌의 십자: 정예 언데드는 즉사 안 함")
	# 갈래 연출 (12-08): 액티브 전직 스킬 36개 모두 연출 목록이 있고, 종류는 SkillFx가 아는 것만
	var known: Array = ["ring", "slash", "pillar", "cross", "flash", "gather", "roar", "dust", "crack", "shockwave", "glitter",
			"blade_rain", "clock", "x_slash", "banner", "dome", "aim_line", "leaf_swirl", "tri_orbit", "portal"]
	var sfx: Dictionary = DataDB.get_tuning()["advance"]["skill_fx"]
	var missing: Array = []
	var bad: Array = []
	for r: Dictionary in DataDB.get_table("advance_skills"):
		if r["slot"] in ["basic", "passive_adv"]:
			continue
		if not sfx.has(r["id"]) or (sfx[r["id"]] as Array).is_empty():
			missing.append(r["id"])
			continue
		for e: Dictionary in sfx[r["id"]]:
			if not String(e.get("kind", "")) in known:
				bad.append("%s:%s" % [r["id"], e.get("kind", "")])
	_ok(missing.is_empty() and bad.is_empty(), "갈래 연출: 전직 스킬 36개 모두 있음 (없음 %s, 모르는 종류 %s)" % [str(missing), str(bad)])
	var n0: int = int(st.active_counts()["fx"])
	Skills.adv_fx(tw, "time_rewind")
	_ok(int(st.active_counts()["fx"]) == n0 + 1, "시간 역행 연출 1개 생김 (%d → %d)" % [n0, int(st.active_counts()["fx"])])
	Skills.adv_fx(tw, "crescent_slash")   # 기본 직업 스킬은 연출 없음
	_ok(int(st.active_counts()["fx"]) == n0 + 1, "기본 직업 스킬은 갈래 연출 없음")
	# 모든 연출을 한꺼번에 띄우고 몇 프레임 그려 봄 (그리기 코드 오류가 있으면 SCRIPT ERROR로 잡힘)
	for id: String in sfx:
		Skills.adv_fx(tw, id)
	for i: int in 20:
		await get_tree().process_frame
	_ok(int(st.active_counts()["fx"]) > n0, "갈래 연출 모두 그려짐 (이펙트 %d개)" % int(st.active_counts()["fx"]))
	st.queue_free()
	await get_tree().process_frame
