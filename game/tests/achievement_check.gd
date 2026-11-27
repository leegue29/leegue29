extends Node
## 업적 점검 (기획서 9-8, 앞서 해보기 40층까지 10개): 사건마다 달성, 계정 데이터 저장, 저장 없는 테스트 전투는 달성 안 함, 화면.
## 실행 (game 폴더에서):
##   godot --headless --path . --fixed-fps 60 res://tests/achievement_check.tscn

var _fails: int = 0


func _ok(cond: bool, text: String) -> void:
	print("[AchievementCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _reset(diff: GameState.Difficulty) -> void:
	SaveManager.account["achievements"] = {}
	Achievements.pending.clear()
	GameState.new_profile(diff, "fighter")
	GameState.profile["gold"] = 10000000
	Achievements.pending.clear()


func _ready() -> void:
	SaveManager.use_dir("user://test_saves/")
	_ok(Achievements.list().size() == 10, "업적 10개 (40층까지)")
	_no_profile()
	_growth()
	_floors_and_bosses()
	await _sortie_and_ui()
	_persist()
	SaveManager.account["achievements"] = {}
	SaveManager.save_account()
	GameState.profile = {}
	print("[AchievementCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _no_profile() -> void:
	SaveManager.account["achievements"] = {}
	GameState.profile = {}
	Achievements.on_boss_killed("green_dragon")
	_ok(Achievements.unlocked_count() == 0, "저장 데이터 없는 테스트 전투(자동 플레이 등)에서는 달성 안 함")


func _growth() -> void:
	_reset(GameState.Difficulty.NORMAL)
	var a: Dictionary = Collection.add_char("elf", "SS")
	var b: Dictionary = Collection.add_char("elf", "SS")
	_ok(not Achievements.is_unlocked("first_fusion"), "합성 전에는 첫 합성 없음")
	a["fusion"] = 0.999 - Fusion.grade_rate(a)   # 막대가 거의 찬 상태에서 한 번 더 (재료 1개 = 2%)
	Fusion.apply(a, b, true)
	_ok(Achievements.is_unlocked("first_fusion") and Achievements.is_unlocked("first_sss"), "SS + SS 합성 → 첫 합성, 첫 SSS")
	var got: Array[String] = Achievements.take_pending()
	_ok("first_fusion" in got and "first_sss" in got and Achievements.pending.is_empty(), "알림 대기열: %s" % str(got))
	_ok(not Achievements.is_unlocked("first_awaken"), "보통에서는 각성 없음")
	_reset(GameState.Difficulty.HARD)
	var c: Dictionary = Collection.add_char("mage", "SSS")
	_ok(Achievements.is_unlocked("first_sss"), "SSS를 카드·용병으로 얻어도 첫 SSS")
	c["fusion"] = 0.999 - Fusion.grade_rate(c)
	Fusion.apply(c, Collection.add_char("mage", "SSS"), true)
	_ok(Achievements.is_unlocked("first_awaken"), "어려움 SSS + SSS → 첫 각성")
	_reset(GameState.Difficulty.NORMAL)
	var ids: Array = Collection.class_ids()
	for cls: String in ids:
		Collection.add_char(cls, "C")
	_ok(not Achievements.is_unlocked("collect_all"), "직업 6명만으로는 아직 (%d종)" % (ids.size() + 1))
	for cls: String in ids:
		Collection.add_char(Collection.sub_of(cls), "C")
	_ok(Achievements.is_unlocked("collect_all"), "직업 6 + 하위 6 = 12명 모으기")


func _floors_and_bosses() -> void:
	_reset(GameState.Difficulty.NORMAL)
	GameState.on_floor_cleared(20, [])
	_ok(Achievements.unlocked_count() == 0, "20층 클리어는 업적 아님")
	GameState.on_floor_cleared(40, [])
	_ok(Achievements.is_unlocked("clear40_normal") and not Achievements.is_unlocked("clear40_easy") and not Achievements.is_unlocked("clear40_hard"),
			"보통 40층 클리어 → 보통 업적만")
	Achievements.on_boss_killed("arachnes")
	Achievements.on_boss_killed("silver_dragon")
	_ok(Achievements.is_unlocked("dragon_silver") and not Achievements.is_unlocked("dragon_green"), "실버 드래곤 처치 → 그 업적만")


func _sortie_and_ui() -> void:
	_reset(GameState.Difficulty.NORMAL)
	var roster: Array = GameState.profile["roster"]
	for cls: String in ["paladin", "elf", "dwarf"]:
		roster.append(int(Collection.add_char(cls, "C")["uid"]))
	Achievements.pending.clear()
	GameState.current_floor = 2
	var st: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	st.floor_override = 2
	st.auto_waves = false
	add_child(st)
	_ok(st.party.size() == 5 and Achievements.is_unlocked("party_of_five"), "5명 파티로 출진 → 다섯 영웅")
	await get_tree().process_frame   # process_frame 신호는 노드 _process보다 먼저라 두 번 기다림
	await get_tree().process_frame
	_ok(Achievements.pending.is_empty(), "전투 화면이 알림을 꺼내 보여 줌")
	st.free()
	var lobby: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	add_child(lobby)
	await get_tree().process_frame
	lobby.call("_set_tab", "system")
	await get_tree().process_frame
	_ok(_has_text(lobby, tr("ACH_TITLE") % [1, 10]) and _has_text(lobby, "✓ " + tr("ACH_PARTY_OF_FIVE")), "로비 시스템 탭에 업적 목록 (1/10, 달성 표시)")
	await get_tree().process_frame
	lobby.free()


func _persist() -> void:
	_reset(GameState.Difficulty.EASY)
	GameState.on_floor_cleared(40, [])
	SaveManager.use_dir("user://test_saves/")   # 계정 데이터를 파일에서 다시 읽음
	_ok(Achievements.is_unlocked("clear40_easy"), "업적은 계정 데이터에 바로 저장 (다시 읽어도 남음)")
	GameState.new_profile(GameState.Difficulty.HARD, "elf")
	_ok(Achievements.is_unlocked("clear40_easy"), "다른 난이도 슬롯에서도 유지")


func _has_text(n: Node, t: String) -> bool:
	if n is Label and (n as Label).text.contains(t):
		return true
	for ch: Node in n.get_children():
		if _has_text(ch, t):
			return true
	return false
