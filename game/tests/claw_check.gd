extends Node
## 인형뽑기 검사 (2026-12-28): 코인·꽝 없음·놓침·도움 아이템·저장 검사·화면 흐름(뽑기 한 판, 자동 모두, 층 클리어 메뉴).
## 실행: godot --headless --path . --fixed-fps 60 res://tests/claw_check.tscn
## 화면 캡처(창 모드): godot --path . --resolution 640x360 res://tests/claw_check.tscn -- --shots=폴더

var _fails: int = 0
var _shots: String = ""


func _ok(cond: bool, text: String) -> void:
	print("[ClawCheck] %s %s" % ["OK  " if cond else "FAIL", text])
	if not cond:
		_fails += 1


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.trim_prefix("--shots=")
		elif a.begins_with("--lang="):
			TranslationServer.set_locale(a.trim_prefix("--lang="))
	SaveManager.use_dir("user://test_saves/claw/")
	GameState.new_profile(GameState.Difficulty.NORMAL, "fighter")
	_rules()
	_helpers()
	_saves()
	await _screen()
	await _stage_menu()
	SaveManager.delete_slot(1)
	SaveManager.use_dir(SaveManager.SAVE_DIR)
	GameState.profile = {}
	print("[ClawCheck] 결과: 실패 %d개" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _center(c: Dictionary) -> Vector2:
	return Vector2(float(c["x"]), float(c["y"]))


func _rules() -> void:
	_ok(Claw.coins(Claw.NORMAL) == int(Claw.cfg()["start_coins"]), "새로 시작하면 코인 %d개" % Claw.coins(Claw.NORMAL))
	var got: Array = Claw.grant_floor_coins(20, "dragon", true)
	_ok(got.size() == 2 and int(got[0]["amount"]) == int(Claw.cfg()["coins_dragon_first"]) and Claw.coins(Claw.STAR) == 1, "20층 드래곤 첫 클리어: 코인 2 + 특별 코인 1")
	_ok(Claw.grant_floor_coins(20, "dragon", false).size() == 1, "다시 깨면 보통 코인만")
	var n: int = 0
	for t: String in Claw.cfg()["capsules"]:
		n += int(Claw.cfg()["capsules"][t])
	Claw.fill(Claw.NORMAL)
	var caps: Array = Claw.capsules(Claw.NORMAL)
	var overlap: int = 0
	for i: int in caps.size():
		for k: int in i:
			if caps[i]["z"] == caps[k]["z"] and _center(caps[i]).distance_to(_center(caps[k])) < Claw.radius() * 1.4:
				overlap += 1
	_ok(caps.size() == n and overlap <= 3, "캡슐 %d개, 많이 겹친 것 %d쌍" % [caps.size(), overlap])
	_layers()
	# 꽝 없음: 아무 데나 300번 내려도 늘 하나
	Claw.add_coins(Claw.NORMAL, 1000)
	var empty: int = 0
	var slips: Array = [0, 0]
	for i: int in 300:
		if Collection.inventory_count() > 200:
			GameState.profile["items"] = []
		var center: bool = i % 2 == 0
		var p: Vector2 = _center(Claw.exposed(Claw.NORMAL)[0]) if center else Vector2(randf() * 240.0, randf() * 150.0)
		var before: int = Claw.capsules(Claw.NORMAL).size()
		var r: Dictionary = Claw.pull(Claw.NORMAL, p, [])
		if r["error"] != "" or r["got"].size() != 1 or bool(r["slipped"]) == (r["got"][0] == r["target"]):
			empty += 1
		if r["slipped"]:
			slips[0 if center else 1] += 1
	_ok(empty == 0, "300번 모두 하나씩 나옴 (꽝 없음)")
	_ok(slips[0] < 25 and slips[1] > slips[0] * 2, "가운데를 맞추면 덜 놓침: 가운데 %d/150, 아무 데나 %d/150" % slips)
	var c0: Dictionary = Claw.exposed(Claw.NORMAL)[0]
	_ok(Claw.hold_chance(Claw.NORMAL, _center(c0), []) >= 0.94, "가운데 확률 %.2f" % Claw.hold_chance(Claw.NORMAL, _center(c0), []))
	var sum: float = 0.0
	for o: Dictionary in Claw.grade_odds(Claw.NORMAL) + Claw.grade_odds(Claw.STAR):
		sum += float(o["rate"])
	_ok(absf(sum - 2.0) < 0.001, "보여 주는 등급 확률 합이 100%씩")
	Claw.add_coins(Claw.NORMAL, -9999)
	_ok(Claw.pull(Claw.NORMAL, Vector2.ZERO, [])["error"] == "CLAW_NO_COIN", "코인이 없으면 못 뽑음")


## 두 층: 눌린 것은 못 집고, 위를 걷어내면 집힘. 층을 깨도 걷어낸 자리가 남음
func _layers() -> void:
	var caps: Array = Claw.capsules(Claw.NORMAL)
	var buried: Array = range(caps.size()).filter(func(i: int) -> bool: return not Claw.covers(caps, i).is_empty())
	_ok(caps.size() >= 36 and buried.size() >= 8, "캡슐 %d개 중 %d개가 밑에 깔림" % [caps.size(), buried.size()])
	var want: Dictionary = caps[buried[0]]
	_ok(caps[Claw.target_at(Claw.NORMAL, _center(want))] != want, "깔린 캡슐은 바로 위로 내려도 못 집음")
	Claw.add_coins(Claw.NORMAL, 50)
	var spent: int = 0
	while not Claw.covers(caps, caps.find(want)).is_empty() and spent < 10:
		Claw.pull(Claw.NORMAL, _center(caps[Claw.covers(caps, caps.find(want))[0]]), [], 0.0)
		spent += 1
	var r: Dictionary = Claw.pull(Claw.NORMAL, _center(want), [], 0.0)
	_ok(spent > 0 and r["got"] == [want], "위를 %d개 걷어내고 원하던 캡슐을 집음" % spent)
	var left: int = caps.size()
	GameState.profile["highest"] = 2
	Claw.on_floor_first_clear()
	_ok(Claw.capsules(Claw.NORMAL).size() == left, "다음 층을 깨도 걷어낸 자리가 그대로 (%d개)" % left)
	GameState.profile["highest"] = 70
	Claw.on_floor_first_clear()
	_ok(Claw.capsules(Claw.NORMAL).size() > left, "등급 확률이 바뀌면 새로 채움")
	GameState.profile["highest"] = 0


func _helpers() -> void:
	Claw.add_coins(Claw.NORMAL, 500)
	for id: String in ClawScreen.HELPERS:
		_ok(Consumables.exists(id) and Consumables.icon_texture(id) != null and tr("ITEM_" + id.to_upper()) != "ITEM_" + id.to_upper()
				and not Consumables.item_desc(id).contains("%d"), "도움 아이템 %s: %s" % [Consumables.item_name(id), Consumables.item_desc(id)])
		Consumables.add(id, 200)
	GameState.profile["items"] = []
	var slipped: int = 0
	var ups: int = 0
	var graded: int = 0
	var twins: int = 0
	for i: int in 200:
		if Collection.inventory_count() > 200:
			GameState.profile["items"] = []
			GameState.profile["chars"] = GameState.profile["chars"].slice(0, 3)
		var r: Dictionary = Claw.pull(Claw.NORMAL, Vector2(randf() * 240.0, randf() * 150.0), [Claw.GRIP, Claw.STARDUST, Claw.TWIN])
		slipped += int(r["slipped"])
		twins += int(r["got"].size() == 2)
		for k: int in r["got"].size():
			if r["got"][k]["card"]["type"] in ["character", "equip"]:
				graded += 1
				ups += int(r["star_up"][k])
	_ok(slipped == 0, "강철 집게발: 200번 중 놓침 0")
	_ok(twins == 200, "쌍둥이 집게: 늘 2개")
	_ok(absf(float(ups) / float(graded) - 0.5) < 0.12, "별가루: 등급 상승 %d/%d" % [ups, graded])
	_ok(Consumables.count(Claw.GRIP) < 40, "쓴 만큼 줄어듦 (캡슐에서 새로 나온 것 %d개)" % Consumables.count(Claw.GRIP))
	var lens: int = Consumables.count(Claw.LENS)
	var c: Dictionary = Claw.exposed(Claw.NORMAL)[0]
	var far: Vector2 = _center(c) + Vector2(6, 0)
	_ok(Claw.hold_chance(Claw.NORMAL, far, [Claw.MAGNET]) > Claw.hold_chance(Claw.NORMAL, far, []), "자석 집게: 확률이 오름")
	_ok(Claw.use_instant(Claw.LENS, Claw.NORMAL) == "" and Claw.capsules(Claw.NORMAL).all(func(e: Dictionary) -> bool: return e["seen"]), "감정 돋보기: 등급이 모두 보임")
	_ok(Claw.use_instant(Claw.LENS, Claw.NORMAL) == "CLAW_ALREADY_SEEN" and Consumables.count(Claw.LENS) == lens - 1, "이미 보이면 안 씀")
	_ok(Claw.use_instant(Claw.SHAKE, Claw.NORMAL) == "" and not Claw.capsules(Claw.NORMAL)[0]["seen"], "캡슐 섞기: 새 캡슐")


func _saves() -> void:
	SaveManager.save_current()
	var data: Dictionary = SaveManager.load_slot(1)
	var before: Array = Claw.capsules(Claw.NORMAL).duplicate(true)
	_ok(GameState.sanitize(data) == 0 and data["claw"][Claw.NORMAL].size() == before.size(), "저장했다 불러와도 같은 기계 (고친 곳 0)")
	data["claw"][Claw.NORMAL][0]["card"]["type"] = "???"
	_ok(GameState.sanitize(data) == 1 and not data["claw"].has(Claw.NORMAL), "망가진 기계는 비움")
	data.erase("claw")
	GameState.load_profile(data)
	_ok(Claw.capsules(Claw.NORMAL).size() > 0, "예전 저장(기계 없음)도 열림")


func _shot(name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shots + "/" + name + ".png")


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _screen() -> void:
	var lobby: Control = (load("res://scenes/ui/lobby.tscn") as PackedScene).instantiate() as Control
	GameState.set_flag("starter_pack", "done")
	GameState.profile["shop"]["tier"] = 1
	GameState.profile["gold"] = 50000
	Shop.refresh_stock()
	Claw.add_coins(Claw.STAR, 2)
	add_child(lobby)
	await _wait(0.2)
	await _shot("1_sortie")
	lobby.call("_set_tab", "shop")
	await _wait(0.1)
	await _shot("2_shop")
	lobby.call("_open_claw")
	var cs: ClawScreen = lobby.get_child(lobby.get_child_count() - 1) as ClawScreen
	_ok(cs != null and not (lobby.get("_content") as Control).visible, "상점에서 인형뽑기 화면이 열리고 뒤 화면은 숨음")
	await _wait(0.2)
	await _shot("3_idle")
	Claw.add_coins(Claw.NORMAL, 20 - Claw.coins(Claw.NORMAL))
	cs._reset()
	cs._press_main()
	_ok(cs.state == ClawScreen.State.PLAY and Claw.coins(Claw.NORMAL) == 20, "코인 넣기 → 조종")
	Input.action_press("move_right")
	Input.action_press("move_up")
	var from: Vector2 = cs.pos
	await _wait(0.9)
	await _shot("4_play")
	Input.action_release("move_right")
	Input.action_release("move_up")
	_ok(cs.pos.x > from.x + 15.0 and cs.pos.y < from.y - 15.0, "방향키로 집게가 움직임 %s → %s" % [from.round(), cs.pos.round()])
	cs._press_main()
	_ok(cs.state == ClawScreen.State.DROP and Claw.coins(Claw.NORMAL) == 19, "내리기 → 코인 1개 씀")
	await _wait(0.75)
	await _shot("5_grab")
	cs.skip()
	_ok(cs.state == ClawScreen.State.RESULT, "건너뛰면 바로 결과")
	await _wait(1.0)
	await _shot("6_result")
	cs._reset()
	cs._press_main()
	cs._time_left = 0.05
	await _wait(0.2)
	_ok(cs.state == ClawScreen.State.DROP, "시간이 다 되면 저절로 내려감")
	await _wait(4.5)
	_ok(cs.state == ClawScreen.State.RESULT, "연출이 끝나면 결과")
	cs._reset()
	cs._press_helper(Claw.LENS)
	await _wait(0.1)
	await _shot("7_lens")
	cs._auto(true)
	_ok(Claw.coins(Claw.NORMAL) == 0 and cs.state == ClawScreen.State.RESULT, "자동 모두: 코인을 다 씀")
	await _wait(0.2)
	await _shot("8_auto_all")
	cs._set_kind(Claw.STAR)
	await _wait(0.1)
	await _shot("9_star")
	cs._exit()
	await _wait(0.1)
	_ok((lobby.get("_content") as Control).visible, "나가면 로비로")
	lobby.queue_free()
	await _wait(0.1)


func _stage_menu() -> void:
	GameState.current_floor = 10
	var st: FloorStage = (load("res://scenes/stages/floor.tscn") as PackedScene).instantiate() as FloorStage
	st.floor_override = 10
	st.auto_waves = false
	add_child(st)
	var star: int = Claw.coins(Claw.STAR)
	st._show_rewards()
	_ok(st.rewards_done and st._card_screen._root.visible and Claw.coins(Claw.STAR) == star + 1, "10층 첫 클리어 → 코인 + 특별 코인, 메뉴")
	await _wait(0.3)
	await _shot("10_clear_menu")
	st._on_menu_chosen("claw")
	var cs: ClawScreen = st.get_child(st.get_child_count() - 1) as ClawScreen
	_ok(cs != null, "메뉴에서 인형뽑기 (다음 전투 전)")
	cs._exit()
	await _wait(0.1)
	_ok(st._card_screen._root.visible, "나오면 다시 메뉴")
	st.queue_free()
	await _wait(0.1)
