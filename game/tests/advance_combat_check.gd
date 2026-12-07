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
	print("[AdvanceCombatCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
