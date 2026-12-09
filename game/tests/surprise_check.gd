extends Node
## 깜짝 보상·전멸 안내 점검 (2026-12-09 사용자 요청 '반복이 덜 지루하게'):
## 황금 몬스터(등장·보상), 행운 상자, 점검 층은 운에 안 흔들림, 전멸 화면 안내 두 줄, 보통·어려움 보스 HP 배율.

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[SurpriseCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _make_stage(floor_n: int, force: bool) -> FloorStage:
	var s: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	s.floor_override = floor_n
	s.auto_waves = false
	s.force_surprise = force
	add_child(s)
	return s


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/surprise/")
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	var tun: Dictionary = DataDB.get_tuning()
	var sur: Dictionary = tun["surprise"]
	var saved: Dictionary = sur.duplicate()
	# 보스 HP 배율 (12-09 조금 낮춤)
	var bh: Dictionary = tun["balance"]["boss_hp_by_difficulty"]
	_ok(float(bh["1"][0][1]) < 3.5 and float(bh["1"][1][1]) < 7.5 and float(bh["2"][0][1]) < 4.4 and float(bh["2"][1][1]) < 8.5,
			"보통·어려움 보스 HP 배율이 12-08 값보다 낮음 %s" % str([bh["1"], bh["2"]]))
	_ok(float(sur["golden_chance"]) > 0.0 and float(sur["bonus_chest_chance"]) > 0.0, "깜짝 보상 확률 있음")
	# 1) 점검 층(auto_waves 끔)은 확률 1이어도 안 나옴
	sur["golden_chance"] = 1.0
	sur["bonus_chest_chance"] = 1.0
	var s0: FloorStage = _make_stage(2, false)
	await get_tree().process_frame
	var gold0: int = s0.breakables.filter(func(b: Breakable) -> bool: return b.kind == "crate_gold").size()
	_ok(not s0._roll_golden({"id": "1"}), "점검 층은 황금 몬스터 없음")
	s0.queue_free()
	await get_tree().process_frame
	GameState.in_battle = false
	# 2) 행운 상자
	var s: FloorStage = _make_stage(2, true)
	await get_tree().process_frame
	var gold1: int = s.breakables.filter(func(b: Breakable) -> bool: return b.kind == "crate_gold").size()
	_ok(gold1 == gold0 + 1, "행운 상자 하나 더 (황금 상자 %d → %d)" % [gold0, gold1])
	# 3) 황금 몬스터: 등장은 층마다 한 번
	_ok(s._roll_golden({"id": "1"}) and not s._roll_golden({"id": "1"}), "황금 몬스터는 층마다 최대 1")
	_ok(not s._roll_golden({"id": "1", "elite": true}), "정예는 황금이 안 됨")
	s._golden_count = 0
	s._pending = [{"id": "1"}]
	s._spawn_pending()
	var m: Monster = null
	for n: Node in s._monster_pool.active_nodes():
		if (n as Monster).is_golden:
			m = n as Monster
	_ok(m != null, "웨이브에서 황금 몬스터가 나옴")
	if m != null:
		var plain: int = roundi(Combat.monster_hp(float(Monster.config_for("1")["base_hp"]), 2) * Combat.difficulty_mult("monster_hp") * Combat.balance_hp_mult("monster", 2))
		_ok(m.max_hp > plain, "황금 몬스터는 HP가 더 많음 (%d > %d)" % [m.max_hp, plain])
		var g0: int = int(GameState.profile["gold"])
		m.receive_hit({"damage": 9999999, "from_x": m.position.x - 1.0})
		await get_tree().create_timer(1.5).timeout
		var want: int = int(sur["golden_gold_base"]) + int(sur["golden_gold_per_floor"]) * 2
		_ok(int(GameState.profile["gold"]) - g0 >= want, "황금 몬스터 보상 금화 %d 이상 (+%d)" % [want, int(GameState.profile["gold"]) - g0])
	# 4) 전멸 안내
	var notes: Array = s.wipe_notes()
	_ok(notes.size() == 2 and String(notes[0]).length() > 0 and String(notes[1]).length() > 0, "전멸 안내 두 줄: %s" % str(notes))
	_ok(String(notes[0]).contains(tr("WIPE_ZONE").split("%")[0].strip_edges()) or String(notes[0]).contains("1"), "보스 전에는 구역 안내")
	_ok(String(notes[0]).contains(tr("WIPE_ASSIST").split("%")[0].strip_edges()), "처음 깨기 전에는 재도전 보정 안내")
	s.queue_free()
	await get_tree().process_frame
	GameState.in_battle = false
	# 보스 층: 보스 HP 안내
	var sb: FloorStage = _make_stage(5, false)
	await get_tree().process_frame
	sb._start_boss()
	await get_tree().process_frame
	sb.boss.hp = roundi(sb.boss.max_hp * 0.23)
	var bn: Array = sb.wipe_notes()
	_ok(String(bn[0]).begins_with(tr("WIPE_BOSS_HP") % 23), "보스 HP 23%% 남음 안내: %s" % bn[0])
	# 다음 할 일 우선순위: 강화석이 있으면 강화 안내 (전직·등급이 해당 없을 때)
	Consumables.add(Consumables.STONE, 3)
	var tip: String = sb.wipe_tip()
	_ok(tip != "" and tip != tr("WIPE_TIP_FARM"), "다음 할 일 안내: %s" % tip)
	# 카드 화면에 줄이 뜸
	sb._card_screen.show_menu(tr("UI_GAME_OVER"), ["retry", "lobby"], {}, bn)
	await get_tree().process_frame
	var texts: Array = []
	for l: Node in sb._card_screen.find_children("*", "Label", true, false):
		texts.append((l as Label).text)
	_ok(texts.has(bn[0]) and texts.has(bn[1]), "전멸 메뉴에 안내 두 줄이 보임")
	# 3개 언어 번역
	var missing: Array = []
	for loc: String in ["ko", "en", "zh_CN"]:
		TranslationServer.set_locale(loc)
		for k: String in ["WIPE_BOSS_HP", "WIPE_ZONE", "WIPE_ASSIST", "WIPE_TIP_REQ", "WIPE_TIP_ADVANCE", "WIPE_TIP_GRADE", "WIPE_TIP_ENHANCE", "WIPE_TIP_POTION", "WIPE_TIP_FARM", "SURPRISE_GOLDEN", "SURPRISE_CHEST"]:
			if tr(k) == k:
				missing.append(loc + ":" + k)
	TranslationServer.set_locale("ko")
	_ok(missing.is_empty(), "번역 3개 언어 %s" % str(missing))
	tun["surprise"] = saved
	sb.queue_free()
	GameState.in_battle = false
	print("[SurpriseCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
